import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/study_models.dart';
import '../services/course_repository_service.dart';
import '../services/progress_service.dart';
import '../services/settings_service.dart';
import '../widgets/math_text.dart';
import '../widgets/worddown_scaffold.dart';

enum _LearnStep { inspect, test, finished }

class LearningSessionScreen extends StatefulWidget {
  final String? courseId;
  final String? lessonId;

  const LearningSessionScreen({
    super.key,
    this.courseId,
    this.lessonId,
  });

  @override
  State<LearningSessionScreen> createState() => _LearningSessionScreenState();
}

class _LearningSessionScreenState extends State<LearningSessionScreen> {
  final CourseRepositoryService _repo = CourseRepositoryService();
  final ProgressService _progress = ProgressService();
  final AudioPlayer _audioPlayer = AudioPlayer();

  final List<String> _queue = [];
  final List<String> _recentViews = [];
  final List<String> _testQueue = [];
  final Set<String> _graduated = {};

  _LearnStep _step = _LearnStep.inspect;
  StudyQuestion? _currentQuestion;
  List<ChoiceOption> _shuffledOptions = [];
  String? _selectedOptionId;
  bool? _wasCorrect;
  bool _answerRevealed = false;
  bool _showDetails = false;
  int _initialCount = 0;
  int _cardVersion = 0;

  @override
  void initState() {
    super.initState();
    final scopeIds = (widget.courseId != null || widget.lessonId != null)
        ? _repo.getQuestionIdsForScope(
            courseId: widget.courseId,
            lessonId: widget.lessonId,
          )
        : null;
    final raw = _progress.getToLearnQueue(allowedQuestionIds: scopeIds);
    for (final id in raw) {
      if (_repo.getQuestionById(id) != null) {
        _queue.add(id);
      }
    }
    _initialCount = _queue.length;
    if (_queue.isEmpty) {
      _step = _LearnStep.finished;
    } else {
      _advance();
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _playSfx(String asset) async {
    if (!SettingsService().enableSoundEffects) return;
    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(AssetSource(asset));
    } catch (_) {}
  }

  void _advance() {
    setState(() {
      _selectedOptionId = null;
      _wasCorrect = null;
      _answerRevealed = false;
      _showDetails = false;
      _cardVersion++;

      if (_queue.isEmpty && _testQueue.isEmpty) {
        _step = _LearnStep.finished;
        _currentQuestion = null;
        _playSfx('sounds/finish.mp3');
        return;
      }

      final shouldTest = _testQueue.isNotEmpty &&
          (_recentViews.length >= 3 || _queue.isEmpty);

      if (shouldTest) {
        final nextId = _testQueue.removeAt(0);
        if (_recentViews.contains(nextId)) {
          _recentViews.remove(nextId);
        }
        final q = _repo.getQuestionById(nextId);
        if (q == null) {
          _advance();
          return;
        }
        _currentQuestion = q;
        _shuffledOptions = List<ChoiceOption>.from(q.options);
        if (q.type != QuestionType.formulaTf) {
          _shuffledOptions.shuffle();
        }
        _step = _LearnStep.test;
      } else if (_queue.isNotEmpty) {
        final nextId = _queue.removeAt(0);
        final q = _repo.getQuestionById(nextId);
        if (q == null) {
          _advance();
          return;
        }
        _currentQuestion = q;
        _recentViews.add(nextId);
        _testQueue.add(nextId);
        _step = _LearnStep.inspect;
      }
    });
  }

  Future<void> _handleAutoAnswer(ChoiceOption option) async {
    if (_selectedOptionId != null || _currentQuestion == null) return;
    final correct = option.isCorrect;
    setState(() {
      _selectedOptionId = option.id;
      _wasCorrect = correct;
    });
    await _playSfx(correct ? 'sounds/success.mp3' : 'sounds/fail.mp3');
    await _finalizeTestOutcome(_currentQuestion!.id, correct);
    await Future.delayed(const Duration(milliseconds: 1200));
    if (mounted) {
      setState(() => _showDetails = true);
    }
  }

  Future<void> _handleSelfGrade(bool gotIt) async {
    if (_wasCorrect != null || _currentQuestion == null) return;
    setState(() => _wasCorrect = gotIt);
    await _playSfx(gotIt ? 'sounds/success.mp3' : 'sounds/fail.mp3');
    await _finalizeTestOutcome(_currentQuestion!.id, gotIt);
    if (mounted) {
      setState(() => _showDetails = true);
    }
  }

  Future<void> _finalizeTestOutcome(String questionId, bool correct) async {
    if (correct) {
      _graduated.add(questionId);
      await _progress.graduateFromLearningSession(questionId);
    } else {
      _testQueue.add(questionId);
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _step == _LearnStep.finished) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      if (_step == _LearnStep.inspect || _showDetails) {
        _advance();
        return KeyEventResult.handled;
      }
      if (_step == _LearnStep.test &&
          !(_currentQuestion?.isAutoGraded ?? true) &&
          !_answerRevealed) {
        setState(() => _answerRevealed = true);
        return KeyEventResult.handled;
      }
    }
    if (_step == _LearnStep.test &&
        (_currentQuestion?.isAutoGraded ?? false) &&
        _selectedOptionId == null) {
      final keys = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ];
      final idx = keys.indexOf(event.logicalKey);
      if (idx != -1 && idx < _shuffledOptions.length) {
        _handleAutoAnswer(_shuffledOptions[idx]);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (_step == _LearnStep.finished) {
      return WordDownScaffold(
        title: 'Learning Session',
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.emoji_events_rounded,
                    size: 80, color: Colors.amber),
                const SizedBox(height: 16),
                const Text(
                  'Session Complete!',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  _initialCount == 0
                      ? 'No questions queued in To Learn.'
                      : 'Graduated ${_graduated.length} question(s) into SRS Step 1.',
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Back to Explore',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final q = _currentQuestion!;
    final progressValue =
        _initialCount > 0 ? (_graduated.length / _initialCount) : 0.0;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: WordDownScaffold(
        title: _step == _LearnStep.inspect ? 'Learn Concept' : 'Active Recall',
        maxWidth: WordDownScaffold.responsiveMaxWidth(desktop: 860, mobile: 600),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${_graduated.length} / $_initialCount',
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ),
        ],
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 6,
                  backgroundColor: Colors.white12,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Colors.cyanAccent),
                ),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  switchInCurve: Curves.fastOutSlowIn,
                  switchOutCurve: Curves.fastOutSlowIn,
                  transitionBuilder: (child, animation) {
                    final slide = Tween<Offset>(
                      begin: const Offset(0.25, 0),
                      end: Offset.zero,
                    ).animate(animation);
                    return SlideTransition(
                      position: slide,
                      child: FadeTransition(opacity: animation, child: child),
                    );
                  },
                  child: KeyedSubtree(
                    key: ValueKey<int>(_cardVersion),
                    child: _step == _LearnStep.inspect
                        ? _buildInspectView(q)
                        : _buildTestView(q),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInspectView(StudyQuestion q) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Study this ${q.type.displayLabel.toLowerCase()} — recall comes next',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 16),
                _PromptCard(question: q),
                const SizedBox(height: 16),
                _DetailsSection(question: q, showCorrectAnswer: true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () async {
                await _progress.markAsKnown(q.id);
                _testQueue.remove(q.id);
                _graduated.add(q.id);
                _advance();
              },
              child: const Text('Already Mastered'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.cyan,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 4,
                ),
                onPressed: _advance,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Got It — Next',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTestView(StudyQuestion q) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, animation) =>
                FadeTransition(opacity: animation, child: child),
            child: _showDetails
                ? KeyedSubtree(
                    key: const ValueKey('details'),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _PromptCard(question: q),
                          const SizedBox(height: 16),
                          _DetailsSection(
                            question: q,
                            showCorrectAnswer: true,
                          ),
                        ],
                      ),
                    ),
                  )
                : KeyedSubtree(
                    key: const ValueKey('question'),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            q.type.displayLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 18),
                          ),
                          const SizedBox(height: 16),
                          _PromptCard(question: q),
                          const SizedBox(height: 24),
                          if (q.isAutoGraded) ...[
                            for (final opt in _shuffledOptions)
                              _WordDownOptionButton(
                                option: opt,
                                selectedId: _selectedOptionId,
                                onTap: () => _handleAutoAnswer(opt),
                              ),
                          ] else ...[
                            if (!_answerRevealed)
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.1),
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 20),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                onPressed: () =>
                                    setState(() => _answerRevealed = true),
                                icon: const Icon(Icons.visibility),
                                label: const Text(
                                  'Show Answer',
                                  style: TextStyle(fontSize: 16),
                                ),
                              )
                            else ...[
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration:
                                    WordDownScaffold.glassCardDecoration(
                                  color: Colors.green.withValues(alpha: 0.16),
                                  borderColor:
                                      Colors.greenAccent.withValues(alpha: 0.4),
                                ),
                                child: MathText(q.answerText ?? ''),
                              ),
                              if (_wasCorrect == null) ...[
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.redAccent
                                              .withValues(alpha: 0.25),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 18),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                        ),
                                        onPressed: () =>
                                            _handleSelfGrade(false),
                                        icon: const Icon(Icons.close,
                                            color: Colors.redAccent),
                                        label: const Text('Missed',
                                            style: TextStyle(fontSize: 16)),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green
                                              .withValues(alpha: 0.35),
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 18),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                        ),
                                        onPressed: () => _handleSelfGrade(true),
                                        icon: const Icon(Icons.check,
                                            color: Colors.greenAccent),
                                        label: const Text('Got It',
                                            style: TextStyle(fontSize: 16)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
          ),
        ),
        if (_showDetails) ...[
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.cyan,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 4,
            ),
            onPressed: _advance,
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Continue',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _PromptCard extends StatelessWidget {
  final StudyQuestion question;
  const _PromptCard({required this.question});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: WordDownScaffold.glassCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MathText(
            question.prompt,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          if (question.formula != null &&
              question.formula!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white10),
              ),
              child: MathText(
                question.formula!,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WordDownOptionButton extends StatelessWidget {
  final ChoiceOption option;
  final String? selectedId;
  final VoidCallback onTap;

  const _WordDownOptionButton({
    required this.option,
    required this.selectedId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final revealed = selectedId != null;
    Color bgColor = Colors.white.withValues(alpha: 0.1);
    if (revealed) {
      if (option.isCorrect) {
        bgColor = Colors.green;
      } else if (option.id == selectedId) {
        bgColor = Colors.red;
      } else {
        bgColor = Colors.white.withValues(alpha: 0.05);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
        onPressed: () {
          if (!revealed) onTap();
        },
        child: Column(
          children: [
            MathText(
              option.text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Colors.white),
            ),
            if (revealed &&
                option.trapNote != null &&
                option.trapNote!.isNotEmpty) ...[
              const SizedBox(height: 6),
              MathText(
                'Trap: ${option.trapNote!}',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(color: Colors.amberAccent, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailsSection extends StatelessWidget {
  final StudyQuestion question;
  final bool showCorrectAnswer;

  const _DetailsSection({
    required this.question,
    required this.showCorrectAnswer,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showCorrectAnswer) ...[
          if (question.isAutoGraded)
            for (final opt in question.options.where((o) => o.isCorrect))
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: WordDownScaffold.glassCardDecoration(
                  color: Colors.green.withValues(alpha: 0.18),
                  borderColor: Colors.greenAccent.withValues(alpha: 0.4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Correct Answer',
                      style: TextStyle(
                        color: Colors.greenAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    MathText(opt.text),
                  ],
                ),
              )
          else if (question.answerText != null)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: WordDownScaffold.glassCardDecoration(
                color: Colors.green.withValues(alpha: 0.18),
                borderColor: Colors.greenAccent.withValues(alpha: 0.4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Answer',
                    style: TextStyle(
                      color: Colors.greenAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  MathText(question.answerText!),
                ],
              ),
            ),
        ],
        if (question.explanation.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: WordDownScaffold.glassCardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Explanation',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                MathText(question.explanation),
              ],
            ),
          ),
        if (question.grandIdea != null && question.grandIdea!.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: WordDownScaffold.glassCardDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderColor: Colors.amberAccent.withValues(alpha: 0.35),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Grand Idea / Macro Perspective',
                  style: TextStyle(
                    color: Colors.amberAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                MathText(question.grandIdea!),
              ],
            ),
          ),
      ],
    );
  }
}

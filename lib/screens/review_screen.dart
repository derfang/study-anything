import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/study_models.dart';
import '../services/course_repository_service.dart';
import '../services/progress_service.dart';
import '../services/settings_service.dart';
import '../widgets/math_text.dart';
import '../widgets/worddown_scaffold.dart';

class ReviewScreen extends StatefulWidget {
  final String? courseId;
  final String? lessonId;
  final bool isCramMode;

  const ReviewScreen({
    super.key,
    this.courseId,
    this.lessonId,
    this.isCramMode = false,
  });

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final CourseRepositoryService _repo = CourseRepositoryService();
  final ProgressService _progress = ProgressService();
  final SettingsService _settings = SettingsService();
  final AudioPlayer _audioPlayer = AudioPlayer();

  final List<StudyQuestion> _queue = [];
  int _index = 0;
  int _correctCount = 0;
  List<ChoiceOption> _options = [];
  String? _selectedOptionId;
  bool? _wasCorrect;
  bool _answerRevealed = false;
  bool _showDetails = false;
  int _initialStep = 0;

  @override
  void initState() {
    super.initState();
    _buildQueue();
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  void _buildQueue() {
    final scopeIds = (widget.courseId != null || widget.lessonId != null)
        ? _repo.getQuestionIdsForScope(
            courseId: widget.courseId,
            lessonId: widget.lessonId,
          )
        : null;

    if (widget.isCramMode) {
      final all = scopeIds == null
          ? _repo.allQuestions
          : _repo.allQuestions.where((q) => scopeIds.contains(q.id)).toList();
      _queue.addAll(
        all.where((q) => _settings.isQuestionTypeEnabled(q.type)),
      );
      if (_queue.isEmpty) _queue.addAll(all);
      _queue.shuffle();
    } else {
      final due = _progress.getDueQuestions(allowedQuestionIds: scopeIds);
      for (final p in due) {
        final q = _repo.getQuestionById(p.questionId);
        if (q != null && _settings.isQuestionTypeEnabled(q.type)) {
          _queue.add(q);
        }
      }
      _queue.shuffle();
    }

    _prepareCurrentQuestion();
  }

  void _prepareCurrentQuestion() {
    if (_index >= _queue.length) return;
    final q = _queue[_index];
    _options = List<ChoiceOption>.from(q.options);
    if (q.type != QuestionType.formulaTf) {
      _options.shuffle();
    }
    _selectedOptionId = null;
    _wasCorrect = null;
    _answerRevealed = false;
    _showDetails = false;
    _initialStep = _progress.getProgress(q.id)?.rememberCount ?? 1;
  }

  Future<void> _playSfx(String asset) async {
    if (!_settings.enableSoundEffects) return;
    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(AssetSource(asset));
    } catch (_) {}
  }

  Future<void> _submitAutoChoice(ChoiceOption option) async {
    if (_selectedOptionId != null || _index >= _queue.length) return;
    final q = _queue[_index];
    final correct = option.isCorrect;

    setState(() {
      _selectedOptionId = option.id;
      _wasCorrect = correct;
      if (correct) _correctCount++;
    });

    if (!widget.isCramMode && correct && _initialStep >= 11) {
      await _playSfx('sounds/finish.mp3');
    } else {
      await _playSfx(correct ? 'sounds/success.mp3' : 'sounds/fail.mp3');
    }
    if (!widget.isCramMode) {
      await _progress.recordReview(q.id, correct);
    }
    await Future.delayed(const Duration(milliseconds: 1200));
    if (mounted) {
      setState(() => _showDetails = true);
    }
  }

  Future<void> _submitSelfGrade(bool gotIt) async {
    if (_wasCorrect != null || _index >= _queue.length) return;
    final q = _queue[_index];

    setState(() {
      _wasCorrect = gotIt;
      if (gotIt) _correctCount++;
    });

    if (!widget.isCramMode && gotIt && _initialStep >= 11) {
      await _playSfx('sounds/finish.mp3');
    } else {
      await _playSfx(gotIt ? 'sounds/success.mp3' : 'sounds/fail.mp3');
    }
    if (!widget.isCramMode) {
      await _progress.recordReview(q.id, gotIt);
    }
    if (mounted) {
      setState(() => _showDetails = true);
    }
  }

  Future<void> _overrideOutcome(bool treatAsCorrect) async {
    if (_wasCorrect == null || widget.isCramMode) return;
    final q = _queue[_index];
    if (_wasCorrect == treatAsCorrect) return;

    setState(() {
      if (treatAsCorrect) {
        _correctCount++;
      } else if (_correctCount > 0) {
        _correctCount--;
      }
      _wasCorrect = treatAsCorrect;
    });
    await _progress.overrideReviewOutcome(q.id, _initialStep, treatAsCorrect);
  }

  void _next() {
    setState(() {
      _index++;
      if (_index >= _queue.length) {
        _playSfx('sounds/finish.mp3');
      } else {
        _prepareCurrentQuestion();
      }
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _index >= _queue.length) {
      return KeyEventResult.ignored;
    }
    final q = _queue[_index];
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      if (_showDetails) {
        _next();
        return KeyEventResult.handled;
      }
      if (!q.isAutoGraded && !_answerRevealed) {
        setState(() => _answerRevealed = true);
        return KeyEventResult.handled;
      }
    }
    if (q.isAutoGraded && _selectedOptionId == null) {
      final keys = [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
      ];
      final idx = keys.indexOf(event.logicalKey);
      if (idx != -1 && idx < _options.length) {
        _submitAutoChoice(_options[idx]);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isCramMode ? 'Cram Practice' : 'SRS Review';

    if (_queue.isEmpty || _index >= _queue.length) {
      return WordDownScaffold(
        title: title,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle_outline_rounded,
                    size: 80, color: Colors.greenAccent),
                const SizedBox(height: 16),
                Text(
                  _queue.isEmpty ? 'Nothing Due!' : 'Review Complete!',
                  style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  _queue.isEmpty
                      ? 'All caught up! Use Cram mode in any lesson to practice anytime.'
                      : 'Score: $_correctCount / ${_queue.length}'
                          '${widget.isCramMode ? ' (Cram — SRS unchanged)' : ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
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
                    'Back',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final q = _queue[_index];
    final progressVal = (_index + 1) / _queue.length;
    final stepText = widget.isCramMode ? 'Cram Mode' : 'Step $_initialStep';
    final nextStepText = widget.isCramMode
        ? 'SRS dates unchanged'
        : 'Next: Step ${(_initialStep + 1).clamp(1, 12)}';

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: WordDownScaffold(
        title: title,
        maxWidth: WordDownScaffold.responsiveMaxWidth(desktop: 860, mobile: 600),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${_index + 1} / ${_queue.length}',
                style: const TextStyle(
                  color: Colors.indigoAccent,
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
                  value: progressVal,
                  minHeight: 6,
                  backgroundColor: Colors.white12,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(Color(0xFF6366F1)),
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
                    key: ValueKey<int>(_index),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(opacity: animation, child: child),
                            child: _showDetails
                                ? KeyedSubtree(
                                    key: const ValueKey('review_details'),
                                    child: SingleChildScrollView(
                                      physics: const BouncingScrollPhysics(),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 20, vertical: 18),
                                            decoration: WordDownScaffold
                                                .glassCardDecoration(),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                MathText(
                                                  q.prompt,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w600,
                                                    height: 1.4,
                                                  ),
                                                ),
                                                if (q.formula != null &&
                                                    q.formula!
                                                        .trim()
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 14),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.all(14),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                              alpha: 0.25),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                      border: Border.all(
                                                          color:
                                                              Colors.white10),
                                                    ),
                                                    child: MathText(
                                                      q.formula!,
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          if (q.isAutoGraded)
                                            for (final opt in q.options
                                                .where((o) => o.isCorrect))
                                              Container(
                                                margin: const EdgeInsets.only(
                                                    bottom: 10),
                                                padding:
                                                    const EdgeInsets.all(14),
                                                decoration: WordDownScaffold
                                                    .glassCardDecoration(
                                                  color: Colors.green
                                                      .withValues(alpha: 0.18),
                                                  borderColor: Colors
                                                      .greenAccent
                                                      .withValues(alpha: 0.4),
                                                ),
                                                child: MathText(opt.text),
                                              )
                                          else if (q.answerText != null)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                  bottom: 10),
                                              padding:
                                                  const EdgeInsets.all(14),
                                              decoration: WordDownScaffold
                                                  .glassCardDecoration(
                                                color: Colors.green
                                                    .withValues(alpha: 0.18),
                                                borderColor: Colors.greenAccent
                                                    .withValues(alpha: 0.4),
                                              ),
                                              child: MathText(q.answerText!),
                                            ),
                                          if (q.explanation.isNotEmpty)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                  bottom: 10),
                                              padding:
                                                  const EdgeInsets.all(14),
                                              decoration: WordDownScaffold
                                                  .glassCardDecoration(),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Text(
                                                    'Explanation',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Colors.white70,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  MathText(q.explanation),
                                                ],
                                              ),
                                            ),
                                          if (q.grandIdea != null &&
                                              q.grandIdea!.isNotEmpty)
                                            Container(
                                              padding:
                                                  const EdgeInsets.all(14),
                                              decoration: WordDownScaffold
                                                  .glassCardDecoration(
                                                color: Colors.amber
                                                    .withValues(alpha: 0.12),
                                                borderColor: Colors.amberAccent
                                                    .withValues(alpha: 0.35),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Text(
                                                    'Grand Idea / Macro Perspective',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Colors.amberAccent,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  MathText(q.grandIdea!),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  )
                                : KeyedSubtree(
                                    key: const ValueKey('review_question'),
                                    child: SingleChildScrollView(
                                      physics: const BouncingScrollPhysics(),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            q.type.displayLabel,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 18),
                                          ),
                                          const SizedBox(height: 16),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 20, vertical: 18),
                                            decoration: WordDownScaffold
                                                .glassCardDecoration(),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                MathText(
                                                  q.prompt,
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w600,
                                                    height: 1.4,
                                                  ),
                                                ),
                                                if (q.formula != null &&
                                                    q.formula!
                                                        .trim()
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 14),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.all(14),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                              alpha: 0.25),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                      border: Border.all(
                                                          color:
                                                              Colors.white10),
                                                    ),
                                                    child: MathText(
                                                      q.formula!,
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 24),
                                          if (q.isAutoGraded) ...[
                                            for (final opt in _options)
                                              _ReviewOptionButton(
                                                option: opt,
                                                selectedId: _selectedOptionId,
                                                onTap: () =>
                                                    _submitAutoChoice(opt),
                                              ),
                                          ] else ...[
                                            if (!_answerRevealed)
                                              ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: Colors.white
                                                      .withValues(alpha: 0.1),
                                                  foregroundColor: Colors.white,
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 20),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            16),
                                                  ),
                                                ),
                                                onPressed: () => setState(() =>
                                                    _answerRevealed = true),
                                                icon: const Icon(
                                                    Icons.visibility),
                                                label: const Text(
                                                  'Show Answer',
                                                  style:
                                                      TextStyle(fontSize: 16),
                                                ),
                                              )
                                            else ...[
                                              Container(
                                                padding:
                                                    const EdgeInsets.all(18),
                                                decoration: WordDownScaffold
                                                    .glassCardDecoration(
                                                  color: Colors.green
                                                      .withValues(alpha: 0.16),
                                                  borderColor: Colors
                                                      .greenAccent
                                                      .withValues(alpha: 0.4),
                                                ),
                                                child:
                                                    MathText(q.answerText ?? ''),
                                              ),
                                              if (_wasCorrect == null) ...[
                                                const SizedBox(height: 16),
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child:
                                                          ElevatedButton.icon(
                                                        style: ElevatedButton
                                                            .styleFrom(
                                                          backgroundColor: Colors
                                                              .redAccent
                                                              .withValues(
                                                                  alpha: 0.25),
                                                          foregroundColor:
                                                              Colors.white,
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 18),
                                                          shape:
                                                              RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        16),
                                                          ),
                                                        ),
                                                        onPressed: () =>
                                                            _submitSelfGrade(
                                                                false),
                                                        icon: const Icon(
                                                            Icons.close,
                                                            color: Colors
                                                                .redAccent),
                                                        label: const Text(
                                                            'Missed',
                                                            style: TextStyle(
                                                                fontSize: 16)),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                      child:
                                                          ElevatedButton.icon(
                                                        style: ElevatedButton
                                                            .styleFrom(
                                                          backgroundColor: Colors
                                                              .green
                                                              .withValues(
                                                                  alpha: 0.35),
                                                          foregroundColor:
                                                              Colors.white,
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 18),
                                                          shape:
                                                              RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        16),
                                                          ),
                                                        ),
                                                        onPressed: () =>
                                                            _submitSelfGrade(
                                                                true),
                                                        icon: const Icon(
                                                            Icons.check,
                                                            color: Colors
                                                                .greenAccent),
                                                        label: const Text(
                                                            'Got It',
                                                            style: TextStyle(
                                                                fontSize: 16)),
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
                        const SizedBox(height: 16),
                        if (_showDetails) ...[
                          if (!widget.isCramMode && _wasCorrect == false)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: TextButton(
                                onPressed: () => _overrideOutcome(true),
                                child: const Text(
                                  'I knew this (Override)',
                                  style: TextStyle(color: Colors.cyanAccent),
                                ),
                              ),
                            ),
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
                            onPressed: _next,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _index + 1 >= _queue.length
                                      ? 'Finish'
                                      : 'Continue',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(width: 8),
                                const Icon(Icons.arrow_forward_rounded),
                              ],
                            ),
                          ),
                        ] else
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                stepText,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                nextStepText,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewOptionButton extends StatelessWidget {
  final ChoiceOption option;
  final String? selectedId;
  final VoidCallback onTap;

  const _ReviewOptionButton({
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

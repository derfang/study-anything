import 'package:flutter/material.dart';
import '../models/study_models.dart';
import '../services/course_repository_service.dart';
import '../widgets/math_text.dart';
import '../widgets/worddown_scaffold.dart';

class _EditableOption {
  final String id;
  final TextEditingController textController;
  final TextEditingController trapNoteController;
  bool isCorrect;

  _EditableOption({
    required this.id,
    String text = '',
    String? trapNote,
    this.isCorrect = false,
  })  : textController = TextEditingController(text: text),
        trapNoteController = TextEditingController(text: trapNote ?? '');

  void dispose() {
    textController.dispose();
    trapNoteController.dispose();
  }
}

class QuestionEditorScreen extends StatefulWidget {
  final StudyQuestion? existingQuestion;
  final String? initialCourseId;
  final String? initialLessonId;

  const QuestionEditorScreen({
    super.key,
    this.existingQuestion,
    this.initialCourseId,
    this.initialLessonId,
  });

  @override
  State<QuestionEditorScreen> createState() => _QuestionEditorScreenState();
}

class _QuestionEditorScreenState extends State<QuestionEditorScreen> {
  final CourseRepositoryService _repo = CourseRepositoryService();

  late String _selectedCourseId;
  late String _selectedLessonId;
  late QuestionType _selectedType;

  late final TextEditingController _promptController;
  late final TextEditingController _formulaController;
  late final TextEditingController _answerController;
  late final TextEditingController _explanationController;
  late final TextEditingController _grandIdeaController;
  late final TextEditingController _tagsController;

  final List<_EditableOption> _options = [];
  TextEditingController? _activeController;
  bool _showPreview = true;

  static const List<MapEntry<String, String>> _latexChips = [
    MapEntry(r'$...$', r'$$'),
    MapEntry(r'$$...$$', r'$$$$'),
    MapEntry(r'\frac{a}{b}', r'\frac{}{}'),
    MapEntry(r'\sum', r'\sum_{i=1}^{n} '),
    MapEntry(r'\int', r'\int_{}^{} '),
    MapEntry(r'\log_2', r'\log_2 '),
    MapEntry(r'\lambda', r'\lambda '),
    MapEntry(r'\mu', r'\mu '),
    MapEntry(r'\rho', r'\rho '),
    MapEntry(r'\mathbb{E}', r'\mathbb{E}[]'),
    MapEntry(r'\le', r'\le '),
    MapEntry(r'\ge', r'\ge '),
  ];

  @override
  void initState() {
    super.initState();
    final q = widget.existingQuestion;
    final courses = _repo.courses;

    _selectedCourseId = q?.courseId ??
        widget.initialCourseId ??
        (courses.isNotEmpty ? courses.first.id : 'misc');

    final course = _repo.getCourseById(_selectedCourseId) ?? _repo.miscCourse;
    _selectedCourseId = course.id;

    _selectedLessonId = q?.lessonId ??
        widget.initialLessonId ??
        (course.lessons.isNotEmpty ? course.lessons.first.id : 'misc_inbox');

    _selectedType = q?.type ?? QuestionType.formulaTf;

    _promptController = TextEditingController(text: q?.prompt ?? '');
    _formulaController = TextEditingController(text: q?.formula ?? '');
    _answerController = TextEditingController(text: q?.answerText ?? '');
    _explanationController = TextEditingController(text: q?.explanation ?? '');
    _grandIdeaController = TextEditingController(text: q?.grandIdea ?? '');
    _tagsController = TextEditingController(text: q?.tags.join(', ') ?? '');
    _activeController = _promptController;

    if (q != null && q.options.isNotEmpty) {
      for (final o in q.options) {
        _options.add(_EditableOption(
          id: o.id,
          text: o.text,
          trapNote: o.trapNote,
          isCorrect: o.isCorrect,
        ));
      }
    } else if (_selectedType == QuestionType.formulaTf) {
      _options.addAll([
        _EditableOption(id: 'true', text: 'True', isCorrect: true),
        _EditableOption(id: 'false', text: 'False', isCorrect: false),
      ]);
    } else {
      _options.addAll([
        _EditableOption(id: 'a', isCorrect: true),
        _EditableOption(id: 'b', isCorrect: false),
        _EditableOption(id: 'c', isCorrect: false),
      ]);
    }
  }

  @override
  void dispose() {
    _promptController.dispose();
    _formulaController.dispose();
    _answerController.dispose();
    _explanationController.dispose();
    _grandIdeaController.dispose();
    _tagsController.dispose();
    for (final o in _options) {
      o.dispose();
    }
    super.dispose();
  }

  void _insertLatexSnippet(String snippet) {
    final ctrl = _activeController ?? _promptController;
    final sel = ctrl.selection;
    final text = ctrl.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final nextText = text.replaceRange(start, end, snippet);
    ctrl.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + snippet.length),
    );
    setState(() {});
  }

  Future<void> _save() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prompt cannot be empty.')),
      );
      return;
    }

    final isAuto = _selectedType.isAutoGraded;
    final builtOptions = isAuto
        ? _options
            .where((o) => o.textController.text.trim().isNotEmpty)
            .map((o) => ChoiceOption(
                  id: o.id,
                  text: o.textController.text.trim(),
                  isCorrect: o.isCorrect,
                  trapNote: o.trapNoteController.text.trim().isEmpty
                      ? null
                      : o.trapNoteController.text.trim(),
                ))
            .toList()
        : const <ChoiceOption>[];

    if (isAuto && builtOptions.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least 2 non-empty options.')),
      );
      return;
    }
    if (isAuto && !builtOptions.any((o) => o.isCorrect)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mark at least one option as correct.')),
      );
      return;
    }
    if (!isAuto && _answerController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Answer text cannot be empty.')),
      );
      return;
    }

    final tags = _tagsController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final id = widget.existingQuestion?.id ??
        '$_selectedCourseId:$_selectedLessonId:q_${DateTime.now().millisecondsSinceEpoch}';

    final question = StudyQuestion(
      id: id,
      courseId: _selectedCourseId,
      lessonId: _selectedLessonId,
      type: _selectedType,
      prompt: prompt,
      formula: _formulaController.text.trim().isEmpty
          ? null
          : _formulaController.text.trim(),
      options: builtOptions,
      answerText: isAuto ? null : _answerController.text.trim(),
      explanation: _explanationController.text.trim(),
      grandIdea: _grandIdeaController.text.trim().isEmpty
          ? null
          : _grandIdeaController.text.trim(),
      tags: tags,
      isUserModified: true,
      updatedAt: DateTime.now(),
    );

    await _repo.upsertQuestion(question);
    if (mounted) Navigator.pop(context, true);
  }

  Widget _buildLivePreviewPanel() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: WordDownScaffold.glassCardDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderColor: const Color(0xFF6366F1).withValues(alpha: 0.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.preview_rounded,
                  color: Colors.cyanAccent, size: 18),
              const SizedBox(width: 8),
              const Text(
                'Live Card Preview',
                style: TextStyle(
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Text(
                _selectedType.displayLabel,
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_promptController.text.trim().isEmpty)
            const Text(
              'Start typing a prompt to preview rendered LaTeX...',
              style: TextStyle(color: Colors.white38, fontSize: 14),
            )
          else
            MathText(
              _promptController.text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (_formulaController.text.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: MathText(
                _formulaController.text,
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (_selectedType.isAutoGraded)
            for (final o in _options)
              if (o.textController.text.trim().isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: o.isCorrect
                        ? Colors.green.withValues(alpha: 0.22)
                        : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: o.isCorrect ? Colors.greenAccent : Colors.white12,
                    ),
                  ),
                  child: MathText(o.textController.text),
                )
          else if (_answerController.text.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: WordDownScaffold.glassCardDecoration(
                color: Colors.green.withValues(alpha: 0.16),
                borderColor: Colors.greenAccent.withValues(alpha: 0.4),
                radius: 12,
              ),
              child: MathText(_answerController.text),
            ),
          if (_explanationController.text.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            MathText(
              _explanationController.text,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFormFields(
    List<StudyCourse> courses,
    StudyCourse currentCourse,
    List<StudyLesson> lessons,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: currentCourse.id,
                isExpanded: true,
                dropdownColor: const Color(0xFF1E293B),
                decoration:
                    WordDownScaffold.glassInputDecoration(label: 'Course'),
                items: courses
                    .map((c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            c.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: widget.existingQuestion != null
                    ? null
                    : (val) {
                        if (val == null) return;
                        final nextC = _repo.getCourseById(val);
                        setState(() {
                          _selectedCourseId = val;
                          _selectedLessonId =
                              nextC != null && nextC.lessons.isNotEmpty
                                  ? nextC.lessons.first.id
                                  : 'quick_notes';
                        });
                      },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: lessons.any((l) => l.id == _selectedLessonId)
                    ? _selectedLessonId
                    : (lessons.isNotEmpty ? lessons.first.id : null),
                isExpanded: true,
                dropdownColor: const Color(0xFF1E293B),
                decoration:
                    WordDownScaffold.glassInputDecoration(label: 'Lesson'),
                items: lessons
                    .map((l) => DropdownMenuItem(
                          value: l.id,
                          child: Text(
                            l.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: widget.existingQuestion != null
                    ? null
                    : (val) {
                        if (val != null) {
                          setState(() => _selectedLessonId = val);
                        }
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<QuestionType>(
          initialValue: _selectedType,
          isExpanded: true,
          dropdownColor: const Color(0xFF1E293B),
          decoration:
              WordDownScaffold.glassInputDecoration(label: 'Question Type'),
          items: QuestionType.values
              .map((t) => DropdownMenuItem(
                    value: t,
                    child: Text(t.displayLabel),
                  ))
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedType = val);
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _promptController,
          maxLines: 3,
          onTap: () => _activeController = _promptController,
          onChanged: (_) => setState(() {}),
          decoration: WordDownScaffold.glassInputDecoration(
            label: 'Prompt / Question (supports \$...\$ and \$\$...\$\$)',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _formulaController,
          maxLines: 2,
          onTap: () => _activeController = _formulaController,
          onChanged: (_) => setState(() {}),
          decoration: WordDownScaffold.glassInputDecoration(
            label: 'Highlighted Formula (optional, e.g. \$\$L = \\lambda W\$\$)',
          ),
        ),
        const SizedBox(height: 16),
        if (_selectedType.isAutoGraded) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Answer Options',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _options.add(_EditableOption(
                      id: 'opt_${_options.length + 1}',
                    ));
                  });
                },
                icon: const Icon(Icons.add),
                label: const Text('Add Option'),
              ),
            ],
          ),
          for (int i = 0; i < _options.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: WordDownScaffold.glassCardDecoration(),
              child: Column(
                children: [
                  Row(
                    children: [
                      Checkbox(
                        value: _options[i].isCorrect,
                        onChanged: (v) {
                          setState(() {
                            _options[i].isCorrect = v ?? false;
                          });
                        },
                      ),
                      const Text('Correct'),
                      const Spacer(),
                      if (_options.length > 2)
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.redAccent),
                          onPressed: () {
                            setState(() {
                              _options[i].dispose();
                              _options.removeAt(i);
                            });
                          },
                        ),
                    ],
                  ),
                  TextField(
                    controller: _options[i].textController,
                    onTap: () => _activeController = _options[i].textController,
                    onChanged: (_) => setState(() {}),
                    decoration: WordDownScaffold.glassInputDecoration(
                      label: 'Option ${i + 1} Text',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _options[i].trapNoteController,
                    onTap: () =>
                        _activeController = _options[i].trapNoteController,
                    decoration: WordDownScaffold.glassInputDecoration(
                      label: 'Trap Note (optional)',
                    ),
                  ),
                ],
              ),
            ),
        ] else ...[
          TextField(
            controller: _answerController,
            maxLines: 3,
            onTap: () => _activeController = _answerController,
            onChanged: (_) => setState(() {}),
            decoration: WordDownScaffold.glassInputDecoration(
              label: 'Answer (shown on reveal)',
            ),
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _explanationController,
          maxLines: 3,
          onTap: () => _activeController = _explanationController,
          onChanged: (_) => setState(() {}),
          decoration: WordDownScaffold.glassInputDecoration(
            label: 'Explanation / Intuition',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _grandIdeaController,
          maxLines: 2,
          onTap: () => _activeController = _grandIdeaController,
          decoration: WordDownScaffold.glassInputDecoration(
            label: 'Grand Idea / Macro Perspective (optional)',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _tagsController,
          decoration: WordDownScaffold.glassInputDecoration(
            label: 'Tags (comma-separated, e.g. entropy, formula)',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final courses = _repo.courses;
    final currentCourse =
        _repo.getCourseById(_selectedCourseId) ?? _repo.miscCourse;
    final lessons = currentCourse.lessons;

    return WordDownScaffold(
      title: widget.existingQuestion == null ? 'New Question' : 'Edit Question',
      maxWidth: WordDownScaffold.responsiveMaxWidth(desktop: 1120, mobile: 640),
      actions: [
        IconButton(
          icon: Icon(_showPreview ? Icons.visibility : Icons.visibility_off),
          tooltip: 'Toggle Live LaTeX Preview',
          onPressed: () => setState(() => _showPreview = !_showPreview),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check, color: Colors.cyanAccent),
            label: const Text(
              'Save',
              style: TextStyle(
                color: Colors.cyanAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
      body: Column(
        children: [
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _latexChips.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final chip = _latexChips[idx];
                return ActionChip(
                  label: Text(
                    chip.key,
                    style: const TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      color: Colors.white,
                    ),
                  ),
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  side: const BorderSide(color: Colors.white12),
                  onPressed: () => _insertLatexSnippet(chip.value),
                );
              },
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820 && _showPreview;
                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.all(20),
                          child: _buildFormFields(
                            courses,
                            currentCourse,
                            lessons,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(0, 20, 20, 20),
                          child: _buildLivePreviewPanel(),
                        ),
                      ),
                    ],
                  );
                }

                return ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (_showPreview) ...[
                      _buildLivePreviewPanel(),
                      const SizedBox(height: 18),
                    ],
                    _buildFormFields(courses, currentCourse, lessons),
                    const SizedBox(height: 32),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

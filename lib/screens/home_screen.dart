import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/study_models.dart';
import '../services/course_repository_service.dart';
import '../services/progress_service.dart';
import '../services/sync_service.dart';
import '../widgets/math_text.dart';
import '../widgets/worddown_scaffold.dart';
import 'learning_session_screen.dart';
import 'lesson_detail_screen.dart';
import 'question_editor_screen.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'sync_status_screen.dart';

const String _aiPromptTemplate = '''
Turn the lesson notes below into a StudyAnything Lesson JSON pack so I don't forget the formulas, edge cases, and big-picture intuition.

Rules:
1. Output ONLY valid JSON.
2. Use LaTeX math wrapped in \$...\$ for inline math and \$\$...\$\$ for display formulas. Escape backslashes in JSON strings (e.g., "\\\\frac{a}{b}").
3. Mix these question types:
   - "formula_tf": Formula in "formula" that is exact OR has a subtle realistic trap (sign flip, wrong denominator, missing log base, rho vs 1-rho). Options must be True and False with "trapNote".
   - "formula_mcq": Pick the exact true formula among 3-4 close look-alike distractors.
   - "concept_mcq": Key definitions, assumptions, or boundary conditions.
   - "strategy_mcq": Grand Idea / problem-solving approach — which law/trick unlocks a given setup.
   - "short_recall": Short self-graded recall question with "answerText".
   - "grand_idea_recall": Macro perspective / intuition behind a formula ("Why does it have this shape?"), with "answerText".
4. Always fill "explanation" and, where helpful, "grandIdea".

JSON Schema:
{
  "id": "lesson_slug",
  "courseId": "course_slug",
  "title": "Lesson Title",
  "summary": "1-sentence summary",
  "order": 1,
  "questions": [
    {
      "id": "course_slug:lesson_slug:q1",
      "type": "formula_tf",
      "prompt": "Is this formula true?",
      "formula": "\$\$H(X) = -\\\\sum_{x} p(x) \\\\log_2 p(x)\$\$",
      "options": [
        { "id": "true", "text": "True", "isCorrect": true },
        { "id": "false", "text": "False", "isCorrect": false, "trapNote": "Explain the trap." }
      ],
      "explanation": "Clear explanation.",
      "grandIdea": "Macro intuition.",
      "tags": ["entropy"]
    }
  ]
}
''';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final CourseRepositoryService _repo = CourseRepositoryService();
  final ProgressService _progress = ProgressService();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedCourseId;

  @override
  void initState() {
    super.initState();
    _repo.changeNotifier.addListener(_onChanged);
    _progress.changeNotifier.addListener(_onChanged);
    if (_repo.courses.isNotEmpty) {
      _selectedCourseId = _repo.courses.first.id;
    }
  }

  @override
  void dispose() {
    _repo.changeNotifier.removeListener(_onChanged);
    _progress.changeNotifier.removeListener(_onChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {
      if (_selectedCourseId == null ||
          _repo.getCourseById(_selectedCourseId!) == null) {
        _selectedCourseId =
            _repo.courses.isNotEmpty ? _repo.courses.first.id : null;
      }
    });
  }

  Future<void> _showImportDialog() async {
    final pasteCtrl = TextEditingController();
    String? targetCourseId = _selectedCourseId;
    bool queueImported = true;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Import AI Lesson JSON'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(text: _aiPromptTemplate),
                          );
                          if (!ctx.mounted) return;
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('AI Prompt Template copied!'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('Copy AI Prompt'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final res = await FilePicker.platform.pickFiles(
                            type: FileType.custom,
                            allowedExtensions: ['json'],
                          );
                          if (res != null && res.files.single.path != null) {
                            final raw = await File(res.files.single.path!)
                                .readAsString();
                            setDialogState(() {
                              pasteCtrl.text = raw;
                              errorText = null;
                            });
                          }
                        },
                        icon: const Icon(Icons.folder_open, size: 16),
                        label: const Text('Pick .json'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: targetCourseId,
                    isExpanded: true,
                    decoration: WordDownScaffold.glassInputDecoration(
                      label: 'Target Course (optional override)',
                    ),
                    dropdownColor: const Color(0xFF1E293B),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'Auto-detect from JSON (or Misc)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final c in _repo.courses)
                        DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(
                            c.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setDialogState(() => targetCourseId = v),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: queueImported,
                    onChanged: (v) =>
                        setDialogState(() => queueImported = v ?? true),
                    title: const Text(
                      'Add imported questions to To Learn',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pasteCtrl,
                    maxLines: 8,
                    decoration: WordDownScaffold.glassInputDecoration(
                      label: 'JSON Payload',
                      hint: 'Paste AI-generated Lesson or Course JSON here...',
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  final res = await _repo.importJson(
                    pasteCtrl.text,
                    targetCourseId: targetCourseId,
                    queueForLearning: queueImported,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(res.summary)),
                  );
                } catch (e) {
                  setDialogState(() => errorText = 'Invalid JSON: $e');
                }
              },
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showNewCourseDialog() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('New Course'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: WordDownScaffold.glassInputDecoration(
                label: 'Course Title (e.g. Stochastic Processes)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              decoration: WordDownScaffold.glassInputDecoration(
                label: 'Description (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              final created = await _repo.createCourse(
                title: titleCtrl.text.trim(),
                description: descCtrl.text.trim(),
              );
              setState(() => _selectedCourseId = created.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  Future<void> _showNewLessonDialog(StudyCourse course) async {
    final titleCtrl = TextEditingController();
    final summaryCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('New Lesson in ${course.title}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: WordDownScaffold.glassInputDecoration(
                label: 'Lesson Title',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: summaryCtrl,
              decoration: WordDownScaffold.glassInputDecoration(
                label: 'Summary (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty) return;
              await _repo.createLesson(
                courseId: course.id,
                title: titleCtrl.text.trim(),
                summary: summaryCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalDue = _progress.dueQuestions.length;
    final totalToLearn = _progress.queuedQuestionsToLearn.length;
    final totalMastered = _progress.knownQuestionIds.length;
    final totalLearning = _progress.allQuestionsCountInProgress;

    final courses = _repo.courses;
    final selectedCourse = _selectedCourseId != null
        ? _repo.getCourseById(_selectedCourseId!)
        : (courses.isNotEmpty ? courses.first : null);
    final searchResults = _searchQuery.isEmpty
        ? const <StudyQuestion>[]
        : _repo.searchQuestions(_searchQuery);

    return WordDownScaffold(
      title: 'StudyAnything',
      maxWidth: WordDownScaffold.responsiveMaxWidth(desktop: 920, mobile: 640),
      actions: [
        AnimatedBuilder(
          animation: Listenable.merge([
            SyncService().isSyncing,
            SyncService().lastSynced,
            SyncService().lastError,
          ]),
          builder: (context, _) {
            final sync = SyncService();
            final Widget icon;
            final String tip;
            if (sync.isSyncing.value) {
              tip = 'Syncing with cloud...';
              icon = const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.cyanAccent),
                ),
              );
            } else if (sync.lastError.value != null && sync.isLoggedIn) {
              tip = 'Sync Error: ${sync.lastError.value}';
              icon = const Icon(Icons.cloud_off, color: Colors.redAccent);
            } else if (sync.isFullySynced) {
              tip = 'Cloud Synced';
              icon = const Icon(Icons.cloud_done, color: Colors.greenAccent);
            } else {
              tip = sync.isLoggedIn
                  ? 'Cloud Sync (tap to sync)'
                  : 'Local-Only (tap to sign in & sync)';
              icon = const Icon(Icons.cloud_queue, color: Colors.white60);
            }
            return IconButton(
              tooltip: tip,
              icon: icon,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SyncStatusScreen()),
                );
              },
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.auto_awesome),
          tooltip: 'Import AI JSON / Copy Prompt',
          onPressed: _showImportDialog,
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          tooltip: 'Quick Question',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => QuestionEditorScreen(
                  initialCourseId: selectedCourse?.id ?? 'misc',
                  initialLessonId: selectedCourse != null &&
                          selectedCourse.lessons.isNotEmpty
                      ? selectedCourse.lessons.first.id
                      : 'misc_inbox',
                ),
              ),
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.settings),
          tooltip: 'Settings & Data',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            );
          },
        ),
      ],
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Explore',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Turn lessons into bite-sized math checks and master formulas permanently.',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // WordDown Review Banner
                  if (totalDue > 0)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.primaryColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: theme.primaryColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.access_time_filled,
                            color: theme.primaryColor,
                            size: 32,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Time to review!',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  'You have $totalDue question(s) due for practice.',
                                  style: const TextStyle(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.primaryColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ReviewScreen(),
                                ),
                              );
                            },
                            child: const Text('Review Now'),
                          ),
                        ],
                      ),
                    ),

                  // WordDown Learning Session Banner
                  if (totalToLearn > 0)
                    Container(
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.cyan.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.cyan.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.queue_play_next,
                            color: Colors.cyan,
                            size: 32,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'New concepts to learn!',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  'You have $totalToLearn question(s) in your queue.',
                                  style: const TextStyle(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.cyan,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const LearningSessionScreen(),
                                ),
                              );
                            },
                            child: const Text(
                              'Learn Now',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // WordDown Glassmorphic Search Bar
                  Container(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) =>
                          setState(() => _searchQuery = val.trim()),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText:
                            'Search formulas, concepts, grand ideas, or tags...',
                        hintStyle: const TextStyle(color: Colors.white54),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.1),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: theme.colorScheme.primary,
                            width: 2,
                          ),
                        ),
                        prefixIcon:
                            const Icon(Icons.search, color: Colors.white70),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear,
                                    color: Colors.white70),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  if (_searchQuery.isNotEmpty) ...[
                    Text(
                      'Search Results (${searchResults.length})',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    // My Progress Stat Tabs (WordDown style)
                    Text(
                      'My Progress',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _ProgressStatCard(
                            label: 'To Learn',
                            value: totalToLearn,
                            color: Colors.cyanAccent,
                            icon: Icons.bolt,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ProgressStatCard(
                            label: 'Learning',
                            value: totalLearning,
                            color: const Color(0xFF6366F1),
                            icon: Icons.trending_up,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ProgressStatCard(
                            label: 'Mastered',
                            value: totalMastered,
                            color: Colors.greenAccent,
                            icon: Icons.verified_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Courses Header + Quick Authoring
                    Row(
                      children: [
                        Text(
                          'Courses',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _showImportDialog,
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          label: const Text('AI Import'),
                        ),
                        TextButton.icon(
                          onPressed: _showNewCourseDialog,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Course'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // WordDown-style Course Dropdown Selector
                    if (courses.isNotEmpty)
                      Container(
                        decoration: WordDownScaffold.glassCardDecoration(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: selectedCourse?.id,
                            isExpanded: true,
                            dropdownColor: const Color(0xFF1E293B),
                            icon: const Icon(Icons.keyboard_arrow_down,
                                color: Colors.white70),
                            items: courses.map((c) {
                              final scopeIds =
                                  c.allQuestions.map((q) => q.id).toSet();
                              final due = _progress
                                  .getDueQuestions(allowedQuestionIds: scopeIds)
                                  .length;
                              return DropdownMenuItem<String>(
                                value: c.id,
                                child: Row(
                                  children: [
                                    Icon(
                                      c.isMisc
                                          ? Icons.inbox_rounded
                                          : Icons.menu_book_rounded,
                                      size: 20,
                                      color: c.isMisc
                                          ? Colors.amberAccent
                                          : Colors.indigoAccent,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        c.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      '${c.totalQuestions} Q${due > 0 ? ' · $due due' : ''}',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedCourseId = val);
                              }
                            },
                          ),
                        ),
                      ),

                    if (selectedCourse != null) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showNewLessonDialog(selectedCourse),
                            icon: const Icon(Icons.playlist_add, size: 18),
                            label: const Text('New Lesson'),
                          ),
                          if (selectedCourse.totalQuestions > 0)
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ReviewScreen(
                                      courseId: selectedCourse.id,
                                      isCramMode: true,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.fitness_center, size: 18),
                              label: Text(
                                'Cram ${selectedCourse.title} (${selectedCourse.totalQuestions})',
                              ),
                            ),
                          if (!selectedCourse.isMisc)
                            TextButton.icon(
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: const Color(0xFF1E293B),
                                    title: Text('Delete ${selectedCourse.title}?'),
                                    content: const Text(
                                      'All lessons and questions in this course will be removed.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text(
                                          'Delete',
                                          style: TextStyle(
                                              color: Colors.redAccent),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await _repo.deleteCourse(selectedCourse.id);
                                }
                              },
                              icon: const Icon(Icons.delete_outline,
                                  size: 18, color: Colors.redAccent),
                              label: const Text(
                                'Delete Course',
                                style: TextStyle(color: Colors.redAccent),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                  ],
                ],
              ),
            ),

            // Search Results OR Selected Course Lessons
            if (_searchQuery.isNotEmpty)
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (searchResults.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text(
                            'No matching questions found.',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ),
                      );
                    }
                    final q = searchResults[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: WordDownScaffold.glassCardDecoration(),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                        title: MathText(q.prompt),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${q.type.displayLabel} · ${_progress.getStatusLabel(q.id)}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right,
                            color: Colors.white54),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  QuestionEditorScreen(existingQuestion: q),
                            ),
                          );
                        },
                        ),
                      ),
                    );
                  },
                  childCount: searchResults.isEmpty ? 1 : searchResults.length,
                ),
              )
            else if (selectedCourse != null)
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (selectedCourse.lessons.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(28),
                        decoration: WordDownScaffold.glassCardDecoration(),
                        child: Column(
                          children: [
                            const Text(
                              'No lessons in this course yet.',
                              style: TextStyle(color: Colors.white60),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  _showNewLessonDialog(selectedCourse),
                              icon: const Icon(Icons.add),
                              label: const Text('Create First Lesson'),
                            ),
                          ],
                        ),
                      );
                    }
                    final lesson = selectedCourse.lessons[index];
                    final scopeIds =
                        lesson.questions.map((q) => q.id).toSet();
                    final due = _progress
                        .getDueQuestions(allowedQuestionIds: scopeIds)
                        .length;
                    final toLearn = _progress
                        .getToLearnQueue(allowedQuestionIds: scopeIds)
                        .length;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: WordDownScaffold.glassCardDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderColor: Colors.white.withValues(alpha: 0.08),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                        title: Text(
                          lesson.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (lesson.summary.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                lesson.summary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _MiniPill(
                                  label: '${lesson.questions.length} Qs',
                                  color: Colors.white70,
                                ),
                                if (toLearn > 0)
                                  _MiniPill(
                                    label: '$toLearn To Learn',
                                    color: Colors.cyanAccent,
                                  ),
                                if (due > 0)
                                  _MiniPill(
                                    label: '$due Due',
                                    color: Colors.indigoAccent,
                                  ),
                              ],
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (lesson.questions.isNotEmpty)
                              IconButton(
                                icon: Icon(
                                  toLearn == lesson.questions.length
                                      ? Icons.check_circle
                                      : Icons.add_circle_outline,
                                  color: toLearn > 0
                                      ? Colors.cyanAccent
                                      : Colors.white70,
                                ),
                                tooltip: toLearn > 0
                                    ? 'In To-Learn ($toLearn/${lesson.questions.length}) — tap to add remaining'
                                    : 'Add lesson to To-Learn basket',
                                onPressed: () async {
                                  await _progress.addManyToLearn(scopeIds);
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Added "${lesson.title}" to To Learn.',
                                      ),
                                    ),
                                  );
                                },
                              ),
                            const Icon(Icons.chevron_right,
                                color: Colors.white54),
                          ],
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => LessonDetailScreen(
                                courseId: selectedCourse.id,
                                lessonId: lesson.id,
                              ),
                            ),
                          );
                        },
                        ),
                      ),
                    );
                  },
                  childCount: selectedCourse.lessons.isEmpty
                      ? 1
                      : selectedCourse.lessons.length,
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 36)),
          ],
        ),
      ),
    );
  }
}

class _ProgressStatCard extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final IconData icon;

  const _ProgressStatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const Spacer(),
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

extension _ProgressLearningCount on ProgressService {
  int get allQuestionsCountInProgress =>
      CourseRepositoryService()
          .allQuestions
          .where((q) => getProgress(q.id) != null)
          .length;
}

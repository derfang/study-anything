import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/study_models.dart';
import '../services/course_repository_service.dart';
import '../services/progress_service.dart';
import '../widgets/math_text.dart';
import '../widgets/worddown_scaffold.dart';
import 'learning_session_screen.dart';
import 'question_editor_screen.dart';
import 'review_screen.dart';

class LessonDetailScreen extends StatefulWidget {
  final String courseId;
  final String lessonId;

  const LessonDetailScreen({
    super.key,
    required this.courseId,
    required this.lessonId,
  });

  @override
  State<LessonDetailScreen> createState() => _LessonDetailScreenState();
}

class _LessonDetailScreenState extends State<LessonDetailScreen> {
  final CourseRepositoryService _repo = CourseRepositoryService();
  final ProgressService _progress = ProgressService();

  @override
  void initState() {
    super.initState();
    _repo.changeNotifier.addListener(_onChanged);
    _progress.changeNotifier.addListener(_onChanged);
  }

  @override
  void dispose() {
    _repo.changeNotifier.removeListener(_onChanged);
    _progress.changeNotifier.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lesson = _repo.getLessonById(widget.courseId, widget.lessonId);
    if (lesson == null) {
      return const WordDownScaffold(
        title: 'Lesson',
        body: Center(child: Text('Lesson not found.')),
      );
    }

    final scopeIds = lesson.questions.map((q) => q.id).toSet();
    final dueCount =
        _progress.getDueQuestions(allowedQuestionIds: scopeIds).length;
    final learnCount =
        _progress.getToLearnQueue(allowedQuestionIds: scopeIds).length;

    return WordDownScaffold(
      title: lesson.title,
      maxWidth: WordDownScaffold.responsiveMaxWidth(desktop: 920, mobile: 640),
      actions: [
        IconButton(
          icon: const Icon(Icons.playlist_add_check),
          tooltip: 'Queue All to Learn',
          onPressed: lesson.questions.isEmpty
              ? null
              : () async {
                  await _progress.addManyToLearn(scopeIds);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Queued unlearned questions into To Learn.'),
                    ),
                  );
                },
        ),
        IconButton(
          icon: const Icon(Icons.copy_all),
          tooltip: 'Copy Lesson JSON',
          onPressed: () async {
            final jsonStr =
                _repo.exportLessonJson(widget.courseId, widget.lessonId);
            await Clipboard.setData(ClipboardData(text: jsonStr));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Lesson JSON copied to clipboard.')),
            );
          },
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => QuestionEditorScreen(
                initialCourseId: widget.courseId,
                initialLessonId: widget.lessonId,
              ),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Question'),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 96),
        children: [
          if (lesson.summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                lesson.summary,
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: WordDownScaffold.glassCardDecoration(),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: learnCount == 0
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => LearningSessionScreen(
                                courseId: widget.courseId,
                                lessonId: widget.lessonId,
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.bolt),
                  label: Text(
                    'Learn ($learnCount)',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: dueCount == 0
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ReviewScreen(
                                courseId: widget.courseId,
                                lessonId: widget.lessonId,
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.psychology),
                  label: Text('Review Due ($dueCount)'),
                ),
                OutlinedButton.icon(
                  onPressed: lesson.questions.isEmpty
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ReviewScreen(
                                courseId: widget.courseId,
                                lessonId: widget.lessonId,
                                isCramMode: true,
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.fitness_center),
                  label: Text('Cram All (${lesson.questions.length})'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (lesson.questions.isEmpty)
            Container(
              padding: const EdgeInsets.all(36),
              decoration: WordDownScaffold.glassCardDecoration(),
              child: const Center(
                child: Text(
                  'No questions in this lesson yet.\nTap "Add Question" or import AI JSON.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54),
                ),
              ),
            )
          else
            for (final q in lesson.questions)
              _QuestionTile(
                question: q,
                statusLabel: _progress.getStatusLabel(q.id),
                isInQueue: _progress.isInLearningQueue(q.id),
                isKnown: _progress.isKnown(q.id),
                onEdit: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => QuestionEditorScreen(existingQuestion: q),
                    ),
                  );
                },
                onQueueToggle: () async {
                  if (_progress.isInLearningQueue(q.id)) {
                    await _progress.removeFromLearn(q.id);
                  } else {
                    await _progress.markAsToLearn(q.id);
                  }
                },
                onDelete: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: const Color(0xFF1E293B),
                      title: const Text('Delete Question?'),
                      content: const Text(
                        'This removes the question and its SRS progress.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text(
                            'Delete',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    await _repo.deleteQuestion(q.id);
                  }
                },
              ),
        ],
      ),
    );
  }
}

class _QuestionTile extends StatelessWidget {
  final StudyQuestion question;
  final String statusLabel;
  final bool isInQueue;
  final bool isKnown;
  final VoidCallback onEdit;
  final VoidCallback onQueueToggle;
  final VoidCallback onDelete;

  const _QuestionTile({
    required this.question,
    required this.statusLabel,
    required this.isInQueue,
    required this.isKnown,
    required this.onEdit,
    required this.onQueueToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: WordDownScaffold.glassCardDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderColor: Colors.white.withValues(alpha: 0.06),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      question.type.displayLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.indigoAccent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusLabel,
                      style:
                          const TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      isKnown
                          ? Icons.verified_rounded
                          : (isInQueue
                              ? Icons.check_circle
                              : Icons.add_circle_outline),
                      size: 20,
                      color: isKnown
                          ? Colors.greenAccent
                          : (isInQueue ? Colors.cyanAccent : Colors.white70),
                    ),
                    tooltip: isInQueue
                        ? 'Remove from To-Learn basket'
                        : 'Add to To-Learn basket',
                    onPressed: onQueueToggle,
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    tooltip: 'Edit',
                    onPressed: onEdit,
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline,
                        size: 20, color: Colors.redAccent),
                    tooltip: 'Delete',
                    onPressed: onDelete,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              MathText(question.prompt),
              if (question.formula != null &&
                  question.formula!.trim().isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(12),
                  width: double.infinity,
                  decoration: WordDownScaffold.glassCardDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    radius: 12,
                  ),
                  child: MathText(question.formula!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

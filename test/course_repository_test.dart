import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_anything/models/study_models.dart';
import 'package:study_anything/services/course_repository_service.dart';
import 'package:study_anything/services/progress_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('study_anything_repo_test_');
    await ProgressService().initWithDirectory(tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('mergeBundledCourses preserves user-modified questions and adds new ones', () async {
    final repo = CourseRepositoryService();
    final initialBundled = [
      StudyCourse(
        id: 'info_theory',
        title: 'Information Theory',
        lessons: [
          StudyLesson(
            id: 'l1',
            courseId: 'info_theory',
            title: 'Entropy',
            questions: [
              StudyQuestion(
                id: 'info_theory:l1:q1',
                courseId: 'info_theory',
                lessonId: 'l1',
                type: QuestionType.shortRecall,
                prompt: 'Original prompt',
                answerText: 'Original answer',
                explanation: 'Original explanation',
              ),
            ],
          ),
        ],
      ),
    ];

    await repo.initForTesting(tempDir, bundledCourses: initialBundled);
    final edited = repo
        .getQuestionById('info_theory:l1:q1')!
        .copyWith(prompt: 'User edited prompt');
    await repo.upsertQuestion(edited, queueIfNew: false);

    // Re-merge updated bundled course with new q2 and modified q1
    final updatedBundled = [
      StudyCourse(
        id: 'info_theory',
        title: 'Information Theory',
        lessons: [
          StudyLesson(
            id: 'l1',
            courseId: 'info_theory',
            title: 'Entropy',
            questions: [
              StudyQuestion(
                id: 'info_theory:l1:q1',
                courseId: 'info_theory',
                lessonId: 'l1',
                type: QuestionType.shortRecall,
                prompt: 'Bundled overwrite attempt',
                answerText: 'Original answer',
                explanation: 'Original explanation',
              ),
              StudyQuestion(
                id: 'info_theory:l1:q2',
                courseId: 'info_theory',
                lessonId: 'l1',
                type: QuestionType.shortRecall,
                prompt: 'New bundled question',
                answerText: 'New answer',
                explanation: 'New explanation',
              ),
            ],
          ),
        ],
      ),
    ];

    final added = await repo.mergeBundledCourses(updatedBundled);
    expect(added, 1);
    expect(repo.getQuestionById('info_theory:l1:q1')!.prompt, 'User edited prompt');
    expect(repo.getQuestionById('info_theory:l1:q2')!.prompt, 'New bundled question');
  });

  test('importJson handles markdown-fenced AI lesson JSON', () async {
    final repo = CourseRepositoryService();
    await repo.initForTesting(tempDir);

    const fencedJson = '''
```json
{
  "id": "qt_l2",
  "courseId": "queueing_theory",
  "title": "M/M/c Queues",
  "summary": "Multi-server queues",
  "order": 2,
  "questions": [
    {
      "id": "queueing_theory:qt_l2:q1",
      "type": "formula_tf",
      "prompt": "Stability condition for M/M/c?",
      "formula": "\$\$\\\\rho = \\\\frac{\\\\lambda}{c\\\\mu} < 1\$\$",
      "options": [
        { "id": "t", "text": "True", "isCorrect": true },
        { "id": "f", "text": "False", "isCorrect": false }
      ],
      "explanation": "Total service capacity is c*mu."
    }
  ]
}
```
''';

    final res = await repo.importJson(fencedJson, queueForLearning: true);
    expect(res.questionsImported, 1);
    expect(repo.getQuestionById('queueing_theory:qt_l2:q1'), isNotNull);
    expect(
      ProgressService().isInLearningQueue('queueing_theory:qt_l2:q1'),
      isTrue,
    );
  });

  test('importing a full StudyCourse does not auto-queue all lessons into To Learn', () async {
    final repo = CourseRepositoryService();
    await repo.initForTesting(tempDir);

    const courseJson = '''
{
  "id": "stochastic",
  "title": "Stochastic Processes",
  "lessons": [
    {
      "id": "l1",
      "title": "Markov Chains",
      "questions": [
        {
          "id": "stochastic:l1:q1",
          "type": "short_recall",
          "prompt": "Define Markov property",
          "answerText": "Future depends only on present.",
          "explanation": "Memorylessness"
        }
      ]
    }
  ]
}
''';

    await repo.importJson(courseJson);
    expect(ProgressService().isInLearningQueue('stochastic:l1:q1'), isFalse);
  });
}

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_anything/services/progress_service.dart';
import 'package:study_anything/services/settings_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('study_anything_prog_test_');
    await ProgressService().initWithDirectory(tempDir);
    SettingsService().reviewMistakePenalty = 'step1';
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('11-step SRS ladder graduation, advancement, and mastery', () async {
    final progress = ProgressService();
    const qId = 'info_theory:l1:q1';

    await progress.addToLearn(qId);
    expect(progress.isInLearningQueue(qId), isTrue);

    await progress.graduateFromLearningSession(qId);
    expect(progress.isInLearningQueue(qId), isFalse);
    expect(progress.getProgress(qId)?.rememberCount, 1);

    // Advance from Step 1 -> 11 -> Mastered
    for (int step = 1; step <= 11; step++) {
      await progress.recordReview(qId, true);
    }
    expect(progress.isKnown(qId), isTrue);
    expect(progress.getProgress(qId), isNull);
  });

  test('mistake penalty respects step1 vs oneStep', () async {
    final progress = ProgressService();
    const qId = 'queueing_theory:l1:q1';

    await progress.graduateFromLearningSession(qId);
    await progress.recordReview(qId, true); // Step 2
    await progress.recordReview(qId, true); // Step 3
    expect(progress.getProgress(qId)?.rememberCount, 3);

    SettingsService().reviewMistakePenalty = 'oneStep';
    await progress.recordReview(qId, false);
    expect(progress.getProgress(qId)?.rememberCount, 2);

    SettingsService().reviewMistakePenalty = 'step1';
    await progress.recordReview(qId, false);
    expect(progress.getProgress(qId)?.rememberCount, 1);
  });

  test('scoped due filtering isolates courses and lessons', () async {
    final progress = ProgressService();
    await progress.overrideReviewOutcome('c1:l1:q1', 1, false);
    // Force practiceDue into the past by overriding via recordReview? Instead use due check:
    final p = progress.getProgress('c1:l1:q1')!;
    p.practiceDue = DateTime.now().subtract(const Duration(hours: 1));

    await progress.graduateFromLearningSession('c2:l1:q1');
    progress.getProgress('c2:l1:q1')!.practiceDue =
        DateTime.now().subtract(const Duration(hours: 1));

    final c1Due = progress.getDueQuestions(allowedQuestionIds: {'c1:l1:q1'});
    expect(c1Due.map((e) => e.questionId), ['c1:l1:q1']);
  });
}

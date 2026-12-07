import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_anything/models/study_models.dart';
import 'package:study_anything/screens/home_screen.dart';
import 'package:study_anything/screens/review_screen.dart';
import 'package:study_anything/services/course_repository_service.dart';
import 'package:study_anything/services/progress_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('study_anything_ui_test_');
    await ProgressService().initWithDirectory(tempDir);
    await CourseRepositoryService().initForTesting(
      tempDir,
      bundledCourses: [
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
                  type: QuestionType.formulaTf,
                  prompt: 'True or False?',
                  formula: r'$$H(X) \ge 0$$',
                  options: const [
                    ChoiceOption(id: 't', text: 'True', isCorrect: true),
                    ChoiceOption(id: 'f', text: 'False', isCorrect: false),
                  ],
                  explanation: 'Discrete entropy is non-negative.',
                ),
              ],
            ),
          ],
        ),
      ],
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('HomeScreen renders Explore layout and courses', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const HomeScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('StudyAnything'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('My Progress'), findsOneWidget);
    expect(find.text('Courses'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Entropy'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Entropy'), findsOneWidget);
  });

  testWidgets('ReviewScreen Cram mode renders question and options',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ReviewScreen(courseId: 'info_theory', isCramMode: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cram Practice'), findsOneWidget);
    expect(find.text('True'), findsOneWidget);
    expect(find.text('False'), findsOneWidget);
  });
}

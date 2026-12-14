import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_anything/models/study_models.dart';

void main() {
  group('StudyModels JSON round-trip', () {
    test('serializes and deserializes all 6 QuestionTypes', () {
      for (final type in QuestionType.values) {
        final q = StudyQuestion(
          id: 'c1:l1:${type.wireName}',
          courseId: 'c1',
          lessonId: 'l1',
          type: type,
          prompt: 'Test prompt for ${type.displayLabel}',
          formula: r'$$H(X) = -\sum p(x)\log p(x)$$',
          options: type.isAutoGraded
              ? const [
                  ChoiceOption(id: 'a', text: 'True', isCorrect: true),
                  ChoiceOption(
                    id: 'b',
                    text: 'False',
                    isCorrect: false,
                    trapNote: 'Missing minus sign',
                  ),
                ]
              : const [],
          answerText: type.isAutoGraded ? null : 'Recall answer text',
          explanation: 'Explanation here',
          grandIdea: 'Macro takeaway',
          tags: const ['entropy', 'math'],
          isUserModified: true,
        );

        final decoded = StudyQuestion.fromJson(q.toJson());
        expect(decoded.id, q.id);
        expect(decoded.type, type);
        expect(decoded.isAutoGraded, type.isAutoGraded);
        expect(decoded.formula, q.formula);
        expect(decoded.grandIdea, 'Macro takeaway');
        expect(decoded.tags, ['entropy', 'math']);
        expect(decoded.isUserModified, isTrue);
      }
    });

    test('StudyCourse computes totalQuestions across lessons', () {
      final course = StudyCourse.fromJson({
        'id': 'info_theory',
        'title': 'Information Theory',
        'lessons': [
          {
            'id': 'l1',
            'title': 'Entropy',
            'order': 1,
            'questions': [
              {
                'id': 'q1',
                'type': 'formula_tf',
                'prompt': 'P1',
                'explanation': 'E1',
                'options': [
                  {'id': 't', 'text': 'True', 'isCorrect': true},
                  {'id': 'f', 'text': 'False', 'isCorrect': false},
                ],
              },
              {
                'id': 'q2',
                'type': 'short_recall',
                'prompt': 'P2',
                'answerText': 'A2',
                'explanation': 'E2',
              },
            ],
          },
        ],
      });

      expect(course.totalQuestions, 2);
      expect(course.lessons.first.questions.first.courseId, 'info_theory');
      expect(course.lessons.first.questions.first.lessonId, 'l1');
    });

    test('bundled Kleinrock queueing_theory.json parses 13 lessons and 200 valid questions', () async {
      final raw = await File('assets/courses/queueing_theory.json').readAsString();
      final course = StudyCourse.fromJson(json.decode(raw) as Map<String, dynamic>);

      expect(course.lessons.length, 13);
      expect(course.totalQuestions, 200);

      final ids = <String>{};
      for (final q in course.allQuestions) {
        expect(ids.add(q.id), isTrue, reason: 'Duplicate ID ${q.id}');
        expect(q.prompt.trim().isNotEmpty, isTrue);
        if (q.type.isAutoGraded) {
          expect(q.options.length, greaterThanOrEqualTo(2));
          expect(q.options.any((o) => o.isCorrect), isTrue);
        } else {
          expect(q.answerText?.trim().isNotEmpty, isTrue);
        }
      }
    });

    test('bundled Sharif information_theory.json parses 33 lessons and 669 valid questions', () async {
      final raw = await File('assets/courses/information_theory.json').readAsString();
      final course = StudyCourse.fromJson(json.decode(raw) as Map<String, dynamic>);

      expect(course.lessons.length, 33);
      expect(course.totalQuestions, 669);

      final ids = <String>{};
      for (final q in course.allQuestions) {
        expect(ids.add(q.id), isTrue, reason: 'Duplicate ID ${q.id}');
        expect(q.prompt.trim().isNotEmpty, isTrue);
        if (q.type.isAutoGraded) {
          expect(q.options.length, greaterThanOrEqualTo(2));
          expect(q.options.any((o) => o.isCorrect), isTrue);
        } else {
          expect(q.answerText?.trim().isNotEmpty, isTrue);
        }
      }
    });
  });
}

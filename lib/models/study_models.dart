import 'dart:convert';

/// Supported active-recall question formats for math and conceptual courses.
enum QuestionType {
  formulaTf,
  formulaMcq,
  conceptMcq,
  strategyMcq,
  shortRecall,
  grandIdeaRecall;

  String get wireName {
    switch (this) {
      case QuestionType.formulaTf:
        return 'formula_tf';
      case QuestionType.formulaMcq:
        return 'formula_mcq';
      case QuestionType.conceptMcq:
        return 'concept_mcq';
      case QuestionType.strategyMcq:
        return 'strategy_mcq';
      case QuestionType.shortRecall:
        return 'short_recall';
      case QuestionType.grandIdeaRecall:
        return 'grand_idea_recall';
    }
  }

  String get displayLabel {
    switch (this) {
      case QuestionType.formulaTf:
        return 'Formula T/F';
      case QuestionType.formulaMcq:
        return 'Formula Look-Alike';
      case QuestionType.conceptMcq:
        return 'Key Concept';
      case QuestionType.strategyMcq:
        return 'Grand Idea / Strategy';
      case QuestionType.shortRecall:
        return 'Short Question';
      case QuestionType.grandIdeaRecall:
        return 'Macro Perspective';
    }
  }

  bool get isAutoGraded {
    switch (this) {
      case QuestionType.formulaTf:
      case QuestionType.formulaMcq:
      case QuestionType.conceptMcq:
      case QuestionType.strategyMcq:
        return true;
      case QuestionType.shortRecall:
      case QuestionType.grandIdeaRecall:
        return false;
    }
  }

  static QuestionType fromWire(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'formula_tf':
      case 'formulatf':
        return QuestionType.formulaTf;
      case 'formula_mcq':
      case 'formulamcq':
        return QuestionType.formulaMcq;
      case 'concept_mcq':
      case 'conceptmcq':
        return QuestionType.conceptMcq;
      case 'strategy_mcq':
      case 'strategymcq':
        return QuestionType.strategyMcq;
      case 'short_recall':
      case 'shortrecall':
        return QuestionType.shortRecall;
      case 'grand_idea_recall':
      case 'grandidearecall':
        return QuestionType.grandIdeaRecall;
      default:
        return QuestionType.conceptMcq;
    }
  }
}

/// An answer choice for auto-graded question types (True/False or MCQ).
class ChoiceOption {
  final String id;
  final String text;
  final bool isCorrect;
  final String? trapNote;

  const ChoiceOption({
    required this.id,
    required this.text,
    required this.isCorrect,
    this.trapNote,
  });

  ChoiceOption copyWith({
    String? id,
    String? text,
    bool? isCorrect,
    String? trapNote,
  }) {
    return ChoiceOption(
      id: id ?? this.id,
      text: text ?? this.text,
      isCorrect: isCorrect ?? this.isCorrect,
      trapNote: trapNote ?? this.trapNote,
    );
  }

  factory ChoiceOption.fromJson(Map<String, dynamic> json, {int fallbackIndex = 0}) {
    return ChoiceOption(
      id: json['id']?.toString().trim().isNotEmpty == true
          ? json['id'].toString().trim()
          : 'opt_$fallbackIndex',
      text: json['text']?.toString() ?? '',
      isCorrect: json['isCorrect'] == true,
      trapNote: json['trapNote']?.toString().trim().isNotEmpty == true
          ? json['trapNote'].toString()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'text': text,
      'isCorrect': isCorrect,
    };
    if (trapNote != null && trapNote!.trim().isNotEmpty) {
      map['trapNote'] = trapNote;
    }
    return map;
  }
}

/// A single bite-sized active-recall question inside a lesson.
class StudyQuestion {
  final String id;
  final String courseId;
  final String lessonId;
  final QuestionType type;
  final String prompt;
  final String? formula;
  final List<ChoiceOption> options;
  final String? answerText;
  final String explanation;
  final String? grandIdea;
  final List<String> tags;
  final bool isUserModified;
  final DateTime updatedAt;

  StudyQuestion({
    required this.id,
    required this.courseId,
    required this.lessonId,
    required this.type,
    required this.prompt,
    this.formula,
    this.options = const [],
    this.answerText,
    required this.explanation,
    this.grandIdea,
    this.tags = const [],
    this.isUserModified = false,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  bool get isAutoGraded => type.isAutoGraded && options.isNotEmpty;

  StudyQuestion copyWith({
    String? id,
    String? courseId,
    String? lessonId,
    QuestionType? type,
    String? prompt,
    String? formula,
    bool clearFormula = false,
    List<ChoiceOption>? options,
    String? answerText,
    bool clearAnswerText = false,
    String? explanation,
    String? grandIdea,
    bool clearGrandIdea = false,
    List<String>? tags,
    bool? isUserModified,
    DateTime? updatedAt,
  }) {
    return StudyQuestion(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      lessonId: lessonId ?? this.lessonId,
      type: type ?? this.type,
      prompt: prompt ?? this.prompt,
      formula: clearFormula ? null : (formula ?? this.formula),
      options: options ?? this.options,
      answerText: clearAnswerText ? null : (answerText ?? this.answerText),
      explanation: explanation ?? this.explanation,
      grandIdea: clearGrandIdea ? null : (grandIdea ?? this.grandIdea),
      tags: tags ?? this.tags,
      isUserModified: isUserModified ?? this.isUserModified,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory StudyQuestion.fromJson(
    Map<String, dynamic> json, {
    String? defaultCourseId,
    String? defaultLessonId,
  }) {
    final cId = (json['courseId']?.toString().trim().isNotEmpty == true)
        ? json['courseId'].toString().trim()
        : (defaultCourseId ?? 'misc');
    final lId = (json['lessonId']?.toString().trim().isNotEmpty == true)
        ? json['lessonId'].toString().trim()
        : (defaultLessonId ?? 'misc_inbox');

    final rawOptions = json['options'] as List<dynamic>? ?? const [];
    final parsedOptions = <ChoiceOption>[];
    for (int i = 0; i < rawOptions.length; i++) {
      final item = rawOptions[i];
      if (item is Map<String, dynamic>) {
        parsedOptions.add(ChoiceOption.fromJson(item, fallbackIndex: i));
      } else if (item is Map) {
        parsedOptions.add(ChoiceOption.fromJson(
          Map<String, dynamic>.from(item),
          fallbackIndex: i,
        ));
      }
    }

    final rawTags = json['tags'] as List<dynamic>? ?? const [];
    final parsedTags = rawTags
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();

    DateTime parsedUpdatedAt = DateTime.now();
    if (json['updatedAt'] != null) {
      final parsed = DateTime.tryParse(json['updatedAt'].toString());
      if (parsed != null) parsedUpdatedAt = parsed;
    }

    final rawId = json['id']?.toString().trim() ?? '';
    final fallbackId =
        '$cId:$lId:${DateTime.now().microsecondsSinceEpoch}';

    return StudyQuestion(
      id: rawId.isNotEmpty ? rawId : fallbackId,
      courseId: cId,
      lessonId: lId,
      type: QuestionType.fromWire(json['type']?.toString()),
      prompt: json['prompt']?.toString() ?? '',
      formula: json['formula']?.toString().trim().isNotEmpty == true
          ? json['formula'].toString()
          : null,
      options: parsedOptions,
      answerText: json['answerText']?.toString().trim().isNotEmpty == true
          ? json['answerText'].toString()
          : null,
      explanation: json['explanation']?.toString() ?? '',
      grandIdea: json['grandIdea']?.toString().trim().isNotEmpty == true
          ? json['grandIdea'].toString()
          : null,
      tags: parsedTags,
      isUserModified: json['isUserModified'] == true,
      updatedAt: parsedUpdatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'courseId': courseId,
      'lessonId': lessonId,
      'type': type.wireName,
      'prompt': prompt,
      'explanation': explanation,
      'tags': tags,
      'isUserModified': isUserModified,
      'updatedAt': updatedAt.toIso8601String(),
    };
    if (formula != null && formula!.trim().isNotEmpty) {
      map['formula'] = formula;
    }
    if (options.isNotEmpty) {
      map['options'] = options.map((o) => o.toJson()).toList();
    }
    if (answerText != null && answerText!.trim().isNotEmpty) {
      map['answerText'] = answerText;
    }
    if (grandIdea != null && grandIdea!.trim().isNotEmpty) {
      map['grandIdea'] = grandIdea;
    }
    return map;
  }
}

/// A lesson within a course containing bite-sized questions.
class StudyLesson {
  final String id;
  final String courseId;
  final String title;
  final String summary;
  final int order;
  final List<StudyQuestion> questions;

  const StudyLesson({
    required this.id,
    required this.courseId,
    required this.title,
    this.summary = '',
    this.order = 0,
    this.questions = const [],
  });

  StudyLesson copyWith({
    String? id,
    String? courseId,
    String? title,
    String? summary,
    int? order,
    List<StudyQuestion>? questions,
  }) {
    return StudyLesson(
      id: id ?? this.id,
      courseId: courseId ?? this.courseId,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      order: order ?? this.order,
      questions: questions ?? this.questions,
    );
  }

  factory StudyLesson.fromJson(
    Map<String, dynamic> json, {
    String? defaultCourseId,
  }) {
    final cId = (json['courseId']?.toString().trim().isNotEmpty == true)
        ? json['courseId'].toString().trim()
        : (defaultCourseId ?? 'misc');
    final lId = (json['id']?.toString().trim().isNotEmpty == true)
        ? json['id'].toString().trim()
        : 'lesson_${DateTime.now().microsecondsSinceEpoch}';

    final rawQuestions = json['questions'] as List<dynamic>? ?? const [];
    final parsedQuestions = <StudyQuestion>[];
    for (final q in rawQuestions) {
      if (q is Map<String, dynamic>) {
        parsedQuestions.add(StudyQuestion.fromJson(
          q,
          defaultCourseId: cId,
          defaultLessonId: lId,
        ));
      } else if (q is Map) {
        parsedQuestions.add(StudyQuestion.fromJson(
          Map<String, dynamic>.from(q),
          defaultCourseId: cId,
          defaultLessonId: lId,
        ));
      }
    }

    return StudyLesson(
      id: lId,
      courseId: cId,
      title: json['title']?.toString() ?? 'Untitled Lesson',
      summary: json['summary']?.toString() ?? '',
      order: (json['order'] is num) ? (json['order'] as num).toInt() : 0,
      questions: parsedQuestions,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'courseId': courseId,
      'title': title,
      'summary': summary,
      'order': order,
      'questions': questions.map((q) => q.toJson()).toList(),
    };
  }
}

/// Top-level course container (or the built-in Miscellaneous bucket).
class StudyCourse {
  final String id;
  final String title;
  final String description;
  final String accentHex;
  final bool isMisc;
  final List<StudyLesson> lessons;

  const StudyCourse({
    required this.id,
    required this.title,
    this.description = '',
    this.accentHex = '#6366F1',
    this.isMisc = false,
    this.lessons = const [],
  });

  int get totalQuestions =>
      lessons.fold(0, (sum, lesson) => sum + lesson.questions.length);

  List<StudyQuestion> get allQuestions =>
      lessons.expand((lesson) => lesson.questions).toList();

  StudyCourse copyWith({
    String? id,
    String? title,
    String? description,
    String? accentHex,
    bool? isMisc,
    List<StudyLesson>? lessons,
  }) {
    return StudyCourse(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      accentHex: accentHex ?? this.accentHex,
      isMisc: isMisc ?? this.isMisc,
      lessons: lessons ?? this.lessons,
    );
  }

  factory StudyCourse.fromJson(Map<String, dynamic> json) {
    final cId = (json['id']?.toString().trim().isNotEmpty == true)
        ? json['id'].toString().trim()
        : 'course_${DateTime.now().microsecondsSinceEpoch}';

    final rawLessons = json['lessons'] as List<dynamic>? ?? const [];
    final parsedLessons = <StudyLesson>[];
    for (final l in rawLessons) {
      if (l is Map<String, dynamic>) {
        parsedLessons.add(StudyLesson.fromJson(l, defaultCourseId: cId));
      } else if (l is Map) {
        parsedLessons.add(StudyLesson.fromJson(
          Map<String, dynamic>.from(l),
          defaultCourseId: cId,
        ));
      }
    }
    parsedLessons.sort((a, b) => a.order.compareTo(b.order));

    return StudyCourse(
      id: cId,
      title: json['title']?.toString() ?? 'Untitled Course',
      description: json['description']?.toString() ?? '',
      accentHex: json['accentHex']?.toString() ?? '#6366F1',
      isMisc: json['isMisc'] == true || cId == 'misc',
      lessons: parsedLessons,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'accentHex': accentHex,
      'isMisc': isMisc,
      'lessons': lessons.map((l) => l.toJson()).toList(),
    };
  }

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}

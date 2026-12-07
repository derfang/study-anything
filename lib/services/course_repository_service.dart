import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import '../models/study_models.dart';
import 'progress_service.dart';
import 'settings_service.dart';
import 'sync_service.dart';

class ImportResult {
  final int coursesAdded;
  final int lessonsAdded;
  final int questionsImported;
  final String summary;

  const ImportResult({
    required this.coursesAdded,
    required this.lessonsAdded,
    required this.questionsImported,
    required this.summary,
  });
}

class CourseRepositoryService {
  static final CourseRepositoryService _instance =
      CourseRepositoryService._internal();
  factory CourseRepositoryService() => _instance;
  CourseRepositoryService._internal();

  final List<StudyCourse> _courses = [];
  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);
  Directory? _overrideDir;

  List<StudyCourse> get courses => List.unmodifiable(_courses);

  StudyCourse? getCourseById(String id) {
    for (final c in _courses) {
      if (c.id == id) return c;
    }
    return null;
  }

  StudyCourse get miscCourse {
    final existing = getCourseById('misc');
    if (existing != null) return existing;
    final created = const StudyCourse(
      id: 'misc',
      title: 'Miscellaneous',
      description: 'Quick-capture questions and standalone concepts.',
      accentHex: '#F59E0B',
      isMisc: true,
      lessons: [
        StudyLesson(
          id: 'misc_inbox',
          courseId: 'misc',
          title: 'Quick Notes & Mixed Concepts',
          summary: 'Standalone formulas and mental models.',
          order: 1,
        ),
      ],
    );
    _courses.add(created);
    return created;
  }

  StudyLesson? getLessonById(String courseId, String lessonId) {
    final course = getCourseById(courseId);
    if (course == null) return null;
    for (final l in course.lessons) {
      if (l.id == lessonId) return l;
    }
    return null;
  }

  StudyQuestion? getQuestionById(String questionId) {
    for (final c in _courses) {
      for (final l in c.lessons) {
        for (final q in l.questions) {
          if (q.id == questionId) return q;
        }
      }
    }
    return null;
  }

  List<StudyQuestion> get allQuestions =>
      _courses.expand((c) => c.allQuestions).toList();

  Set<String> getQuestionIdsForScope({String? courseId, String? lessonId}) {
    final ids = <String>{};
    for (final c in _courses) {
      if (courseId != null && c.id != courseId) continue;
      for (final l in c.lessons) {
        if (lessonId != null && l.id != lessonId) continue;
        for (final q in l.questions) {
          ids.add(q.id);
        }
      }
    }
    return ids;
  }

  List<StudyQuestion> searchQuestions(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return allQuestions.where((item) {
      return item.prompt.toLowerCase().contains(q) ||
          (item.formula?.toLowerCase().contains(q) ?? false) ||
          item.explanation.toLowerCase().contains(q) ||
          (item.grandIdea?.toLowerCase().contains(q) ?? false) ||
          item.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  Future<String> _getAppDir() async {
    if (_overrideDir != null) {
      if (!await _overrideDir!.exists()) {
        await _overrideDir!.create(recursive: true);
      }
      return _overrideDir!.path;
    }
    final Directory dir;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      dir = await getApplicationSupportDirectory();
    } else {
      dir = await getApplicationDocumentsDirectory();
    }
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  Future<File> _localCoursesFile() async {
    final dir = await _getAppDir();
    return File('$dir/local_courses.json');
  }

  @visibleForTesting
  Future<void> initForTesting(
    Directory dir, {
    List<StudyCourse> bundledCourses = const [],
  }) async {
    _overrideDir = dir;
    _courses.clear();
    await _loadLocalCourses();
    if (bundledCourses.isNotEmpty) {
      await mergeBundledCourses(bundledCourses, queueNewQuestions: false);
    }
    changeNotifier.value++;
  }

  Future<void> init() async {
    _courses.clear();
    await _loadLocalCourses();
    await reloadBundledCourses(queueNewQuestions: false);
    miscCourse; // Ensure misc bucket always exists.
    await _saveLocalCourses();
    changeNotifier.value++;
  }

  Future<void> _loadLocalCourses() async {
    try {
      final f = await _localCoursesFile();
      if (await f.exists()) {
        final raw = json.decode(await f.readAsString());
        final list = (raw is Map && raw['courses'] is List)
            ? raw['courses'] as List
            : (raw is List ? raw : const []);
        for (final item in list) {
          if (item is Map) {
            _courses.add(StudyCourse.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading local courses: $e');
    }
  }

  Future<void> _saveLocalCourses() async {
    final f = await _localCoursesFile();
    final payload = {
      'version': 1,
      'updatedAt': DateTime.now().toIso8601String(),
      'courses': _courses.map((c) => c.toJson()).toList(),
    };
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    SyncService().scheduleUpload();
  }

  /// Merges cloud-synced courses into local courses, keeping the newer
  /// `updatedAt` for user-modified questions.
  Future<void> mergeCloudCourses(List<StudyCourse> cloudCourses) async {
    for (final cCourse in cloudCourses) {
      final cIdx = _courses.indexWhere((c) => c.id == cCourse.id);
      if (cIdx == -1) {
        _courses.add(cCourse);
        continue;
      }
      final localCourse = _courses[cIdx];
      final updatedLessons = List<StudyLesson>.from(localCourse.lessons);
      for (final cLesson in cCourse.lessons) {
        final lIdx = updatedLessons.indexWhere((l) => l.id == cLesson.id);
        if (lIdx == -1) {
          updatedLessons.add(cLesson);
          continue;
        }
        final localLesson = updatedLessons[lIdx];
        final updatedQuestions =
            List<StudyQuestion>.from(localLesson.questions);
        for (final cQ in cLesson.questions) {
          final qIdx = updatedQuestions.indexWhere((q) => q.id == cQ.id);
          if (qIdx == -1) {
            updatedQuestions.add(cQ);
          } else {
            final lQ = updatedQuestions[qIdx];
            if (cQ.updatedAt.isAfter(lQ.updatedAt)) {
              updatedQuestions[qIdx] = cQ;
            }
          }
        }
        updatedLessons[lIdx] =
            localLesson.copyWith(questions: updatedQuestions);
      }
      updatedLessons.sort((a, b) => a.order.compareTo(b.order));
      _courses[cIdx] = localCourse.copyWith(lessons: updatedLessons);
    }
    final f = await _localCoursesFile();
    final payload = {
      'version': 1,
      'updatedAt': DateTime.now().toIso8601String(),
      'courses': _courses.map((c) => c.toJson()).toList(),
    };
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    changeNotifier.value++;
  }

  Future<int> reloadBundledCourses({bool queueNewQuestions = false}) async {
    final bundled = await _loadBundledCoursesFromAssets();
    return mergeBundledCourses(bundled, queueNewQuestions: queueNewQuestions);
  }

  Future<List<StudyCourse>> _loadBundledCoursesFromAssets() async {
    final result = <StudyCourse>[];
    try {
      final indexRaw = await rootBundle.loadString('assets/courses/index.json');
      final indexJson = json.decode(indexRaw);
      final paths = (indexJson is Map && indexJson['courses'] is List)
          ? (indexJson['courses'] as List).map((e) => e.toString()).toList()
          : <String>[];
      for (final assetPath in paths) {
        try {
          final courseRaw = await rootBundle.loadString(assetPath);
          final courseJson = json.decode(courseRaw);
          if (courseJson is Map) {
            result.add(
              StudyCourse.fromJson(Map<String, dynamic>.from(courseJson)),
            );
          }
        } catch (e) {
          debugPrint('Failed loading bundled course $assetPath: $e');
        }
      }
    } catch (e) {
      debugPrint('Failed loading assets/courses/index.json: $e');
    }
    return result;
  }

  /// Non-destructively merges [bundled] courses into [_courses].
  /// User-modified questions (`isUserModified == true`) and user-created items are preserved.
  Future<int> mergeBundledCourses(
    List<StudyCourse> bundled, {
    bool queueNewQuestions = false,
  }) async {
    int addedQuestionsCount = 0;
    final newIdsToQueue = <String>[];

    for (final bCourse in bundled) {
      final cIdx = _courses.indexWhere((c) => c.id == bCourse.id);
      if (cIdx == -1) {
        _courses.add(bCourse);
        for (final q in bCourse.allQuestions) {
          addedQuestionsCount++;
          newIdsToQueue.add(q.id);
        }
        continue;
      }

      final existingCourse = _courses[cIdx];
      final updatedLessons = List<StudyLesson>.from(existingCourse.lessons);

      for (final bLesson in bCourse.lessons) {
        final lIdx = updatedLessons.indexWhere((l) => l.id == bLesson.id);
        if (lIdx == -1) {
          updatedLessons.add(bLesson);
          for (final q in bLesson.questions) {
            addedQuestionsCount++;
            newIdsToQueue.add(q.id);
          }
          continue;
        }

        final existingLesson = updatedLessons[lIdx];
        final updatedQuestions = List<StudyQuestion>.from(
          existingLesson.questions,
        );

        for (final bQuestion in bLesson.questions) {
          final qIdx = updatedQuestions.indexWhere((q) => q.id == bQuestion.id);
          if (qIdx == -1) {
            updatedQuestions.add(bQuestion);
            addedQuestionsCount++;
            newIdsToQueue.add(bQuestion.id);
          } else if (!updatedQuestions[qIdx].isUserModified) {
            // Safe to refresh unmodified bundled content
            updatedQuestions[qIdx] = bQuestion;
          }
        }
        updatedLessons[lIdx] = existingLesson.copyWith(
          questions: updatedQuestions,
        );
      }

      updatedLessons.sort((a, b) => a.order.compareTo(b.order));
      _courses[cIdx] = existingCourse.copyWith(lessons: updatedLessons);
    }

    if (queueNewQuestions && newIdsToQueue.isNotEmpty) {
      await ProgressService().addManyToLearn(newIdsToQueue);
    }

    await _saveLocalCourses();
    changeNotifier.value++;
    return addedQuestionsCount;
  }

  // ---------------------------------------------------------------------------
  // CRUD Operations
  // ---------------------------------------------------------------------------

  Future<StudyCourse> createCourse({
    required String title,
    String description = '',
    String accentHex = '#6366F1',
  }) async {
    final slug = _slugify(title);
    var id = slug.isEmpty ? 'course_${DateTime.now().millisecondsSinceEpoch}' : slug;
    if (getCourseById(id) != null) {
      id = '${id}_${DateTime.now().millisecondsSinceEpoch % 10000}';
    }
    final course = StudyCourse(
      id: id,
      title: title.trim(),
      description: description.trim(),
      accentHex: accentHex,
      lessons: const [],
    );
    _courses.add(course);
    await _saveLocalCourses();
    changeNotifier.value++;
    return course;
  }

  Future<void> updateCourse(StudyCourse updated) async {
    final idx = _courses.indexWhere((c) => c.id == updated.id);
    if (idx != -1) {
      _courses[idx] = updated;
      await _saveLocalCourses();
      changeNotifier.value++;
    }
  }

  Future<bool> deleteCourse(String courseId) async {
    if (courseId == 'misc') return false; // Protect built-in Miscellaneous bucket
    final course = getCourseById(courseId);
    if (course == null) return false;
    final qIds = course.allQuestions.map((q) => q.id).toList();
    _courses.removeWhere((c) => c.id == courseId);
    await ProgressService().deleteProgressForQuestionIds(qIds);
    await _saveLocalCourses();
    changeNotifier.value++;
    return true;
  }

  Future<StudyLesson> createLesson({
    required String courseId,
    required String title,
    String summary = '',
  }) async {
    final cIdx = _courses.indexWhere((c) => c.id == courseId);
    if (cIdx == -1) {
      throw ArgumentError('Course $courseId not found');
    }
    final course = _courses[cIdx];
    final slug = _slugify(title);
    var lessonId =
        slug.isEmpty ? 'lesson_${DateTime.now().millisecondsSinceEpoch}' : slug;
    if (course.lessons.any((l) => l.id == lessonId)) {
      lessonId = '${lessonId}_${DateTime.now().millisecondsSinceEpoch % 10000}';
    }
    final lesson = StudyLesson(
      id: lessonId,
      courseId: courseId,
      title: title.trim(),
      summary: summary.trim(),
      order: course.lessons.length + 1,
    );
    final updatedLessons = [...course.lessons, lesson];
    _courses[cIdx] = course.copyWith(lessons: updatedLessons);
    await _saveLocalCourses();
    changeNotifier.value++;
    return lesson;
  }

  Future<void> deleteLesson(String courseId, String lessonId) async {
    final cIdx = _courses.indexWhere((c) => c.id == courseId);
    if (cIdx == -1) return;
    final course = _courses[cIdx];
    final target = getLessonById(courseId, lessonId);
    final qIds = target?.questions.map((q) => q.id).toList() ?? const <String>[];

    final updatedLessons =
        course.lessons.where((l) => l.id != lessonId).toList();
    _courses[cIdx] = course.copyWith(lessons: updatedLessons);
    await ProgressService().deleteProgressForQuestionIds(qIds);
    await _saveLocalCourses();
    changeNotifier.value++;
  }

  Future<void> upsertQuestion(
    StudyQuestion question, {
    bool queueIfNew = true,
  }) async {
    final marked = question.copyWith(
      isUserModified: true,
      updatedAt: DateTime.now(),
    );

    var cIdx = _courses.indexWhere((c) => c.id == marked.courseId);
    if (cIdx == -1) {
      miscCourse;
      cIdx = _courses.indexWhere((c) => c.id == 'misc');
    }
    final course = _courses[cIdx];
    var lIdx = course.lessons.indexWhere((l) => l.id == marked.lessonId);
    final updatedLessons = List<StudyLesson>.from(course.lessons);

    if (lIdx == -1) {
      updatedLessons.add(
        StudyLesson(
          id: marked.lessonId,
          courseId: course.id,
          title: 'Quick Notes',
          order: updatedLessons.length + 1,
          questions: [marked],
        ),
      );
      if (queueIfNew) {
        await ProgressService().addToLearn(marked.id);
      }
    } else {
      final lesson = updatedLessons[lIdx];
      final updatedQuestions = List<StudyQuestion>.from(lesson.questions);
      final qIdx = updatedQuestions.indexWhere((q) => q.id == marked.id);
      if (qIdx == -1) {
        updatedQuestions.add(marked);
        if (queueIfNew) {
          await ProgressService().addToLearn(marked.id);
        }
      } else {
        updatedQuestions[qIdx] = marked;
      }
      updatedLessons[lIdx] = lesson.copyWith(questions: updatedQuestions);
    }

    _courses[cIdx] = course.copyWith(lessons: updatedLessons);
    await _saveLocalCourses();
    changeNotifier.value++;
  }

  Future<void> deleteQuestion(String questionId) async {
    bool removed = false;
    for (int i = 0; i < _courses.length; i++) {
      final c = _courses[i];
      final newLessons = <StudyLesson>[];
      for (final l in c.lessons) {
        final filtered = l.questions.where((q) => q.id != questionId).toList();
        if (filtered.length != l.questions.length) {
          removed = true;
        }
        newLessons.add(l.copyWith(questions: filtered));
      }
      if (removed) {
        _courses[i] = c.copyWith(lessons: newLessons);
        break;
      }
    }
    if (removed) {
      await ProgressService().deleteProgressForQuestionIds([questionId]);
      await _saveLocalCourses();
      changeNotifier.value++;
    }
  }

  // ---------------------------------------------------------------------------
  // AI JSON Import & Export
  // ---------------------------------------------------------------------------

  String _stripMarkdownFences(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      if (firstNewline != -1) {
        trimmed = trimmed.substring(firstNewline + 1);
      }
      if (trimmed.endsWith('```')) {
        trimmed = trimmed.substring(0, trimmed.length - 3);
      }
    }
    return trimmed.trim();
  }

  /// Imports a Course JSON, Backup JSON (`{"courses": [...]}`), Lesson JSON,
  /// or List of Questions JSON produced by an external AI or backup export.
  Future<ImportResult> importJson(
    String rawInput, {
    String? targetCourseId,
    String? targetLessonId,
    bool? queueForLearning,
  }) async {
    final cleaned = _stripMarkdownFences(rawInput);
    final dynamic decoded = json.decode(cleaned);
    final shouldQueue =
        queueForLearning ?? SettingsService().autoQueueImportedQuestions;

    int coursesAdded = 0;
    int lessonsAdded = 0;
    int questionsImported = 0;
    final newQuestionIds = <String>[];

    if (decoded is Map && decoded['courses'] is List) {
      // Full backup format — never auto-queue entire backups unless explicitly requested
      final queueBackup = queueForLearning ?? false;
      for (final cItem in decoded['courses'] as List) {
        if (cItem is Map) {
          final course = StudyCourse.fromJson(Map<String, dynamic>.from(cItem));
          final existed = getCourseById(course.id) != null;
          final mergedCount = await mergeBundledCourses(
            [course],
            queueNewQuestions: false,
          );
          if (!existed) coursesAdded++;
          questionsImported += mergedCount;
          if (queueBackup) {
            newQuestionIds.addAll(course.allQuestions.map((q) => q.id));
          }
        }
      }
    } else if (decoded is Map && decoded['lessons'] is List) {
      // Single StudyCourse JSON — do not auto-queue whole courses unless explicitly requested
      final queueCourse = queueForLearning ?? false;
      final course = StudyCourse.fromJson(Map<String, dynamic>.from(decoded));
      final existed = getCourseById(course.id) != null;
      await mergeBundledCourses([course], queueNewQuestions: false);
      if (!existed) coursesAdded++;
      lessonsAdded += course.lessons.length;
      questionsImported += course.totalQuestions;
      if (queueCourse) {
        newQuestionIds.addAll(course.allQuestions.map((q) => q.id));
      }
    } else if (decoded is Map && decoded['questions'] is List) {
      // Single StudyLesson JSON
      final fallbackCourseId = targetCourseId ??
          (decoded['courseId']?.toString().trim().isNotEmpty == true
              ? decoded['courseId'].toString().trim()
              : 'misc');
      if (getCourseById(fallbackCourseId) == null) {
        await createCourse(
          title: _humanizeSlug(fallbackCourseId),
          description: 'Imported course',
        );
        coursesAdded++;
      }
      final lesson = StudyLesson.fromJson(
        Map<String, dynamic>.from(decoded),
        defaultCourseId: fallbackCourseId,
      );
      await _upsertLessonIntoCourse(fallbackCourseId, lesson);
      lessonsAdded++;
      questionsImported += lesson.questions.length;
      if (shouldQueue) {
        newQuestionIds.addAll(lesson.questions.map((q) => q.id));
      }
    } else if (decoded is List) {
      // Array of StudyQuestions
      final cId = targetCourseId ?? 'misc';
      final lId = targetLessonId ?? 'misc_inbox';
      if (getCourseById(cId) == null) miscCourse;
      for (final item in decoded) {
        if (item is Map) {
          final q = StudyQuestion.fromJson(
            Map<String, dynamic>.from(item),
            defaultCourseId: cId,
            defaultLessonId: lId,
          );
          await upsertQuestion(q, queueIfNew: false);
          questionsImported++;
          if (shouldQueue) newQuestionIds.add(q.id);
        }
      }
    } else {
      throw const FormatException(
        'Unrecognized JSON structure. Expected a Course, Lesson, Questions array, or Backup JSON.',
      );
    }

    if (shouldQueue && newQuestionIds.isNotEmpty) {
      await ProgressService().addManyToLearn(newQuestionIds);
    }

    return ImportResult(
      coursesAdded: coursesAdded,
      lessonsAdded: lessonsAdded,
      questionsImported: questionsImported,
      summary:
          'Imported $questionsImported question(s) ($lessonsAdded lesson(s), $coursesAdded new course(s)).',
    );
  }

  Future<void> _upsertLessonIntoCourse(
    String courseId,
    StudyLesson lesson,
  ) async {
    final cIdx = _courses.indexWhere((c) => c.id == courseId);
    if (cIdx == -1) return;
    final course = _courses[cIdx];
    final updatedLessons = List<StudyLesson>.from(course.lessons);
    final lIdx = updatedLessons.indexWhere((l) => l.id == lesson.id);

    if (lIdx == -1) {
      updatedLessons.add(lesson.copyWith(courseId: courseId));
    } else {
      final existing = updatedLessons[lIdx];
      final mergedQuestions = List<StudyQuestion>.from(existing.questions);
      for (final q in lesson.questions) {
        final qIdx = mergedQuestions.indexWhere((eq) => eq.id == q.id);
        if (qIdx == -1) {
          mergedQuestions.add(q.copyWith(courseId: courseId, lessonId: lesson.id));
        } else {
          mergedQuestions[qIdx] =
              q.copyWith(courseId: courseId, lessonId: lesson.id);
        }
      }
      updatedLessons[lIdx] = existing.copyWith(
        title: lesson.title,
        summary: lesson.summary.isNotEmpty ? lesson.summary : existing.summary,
        questions: mergedQuestions,
      );
    }
    updatedLessons.sort((a, b) => a.order.compareTo(b.order));
    _courses[cIdx] = course.copyWith(lessons: updatedLessons);
    await _saveLocalCourses();
    changeNotifier.value++;
  }

  String exportCourseJson(String courseId) {
    final c = getCourseById(courseId);
    if (c == null) return '{}';
    return c.toPrettyJson();
  }

  String exportLessonJson(String courseId, String lessonId) {
    final l = getLessonById(courseId, lessonId);
    if (l == null) return '{}';
    return const JsonEncoder.withIndent('  ').convert(l.toJson());
  }

  String exportAllBackupJson() {
    return const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'courses': _courses.map((c) => c.toJson()).toList(),
    });
  }

  String _slugify(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  String _humanizeSlug(String slug) {
    return slug
        .split('_')
        .where((s) => s.isNotEmpty)
        .map((s) => s[0].toUpperCase() + s.substring(1))
        .join(' ');
  }
}

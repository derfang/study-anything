import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'settings_service.dart';
import 'sync_service.dart';

class QuestionProgress {
  final String questionId;
  int rememberCount; // 0 to 11 (12 = Mastered)
  DateTime practiceDue;
  DateTime? lastReviewed;

  QuestionProgress({
    required this.questionId,
    required this.rememberCount,
    required this.practiceDue,
    this.lastReviewed,
  });

  factory QuestionProgress.fromJson(Map<String, dynamic> json) {
    DateTime? reviewed;
    if (json['LastReviewed'] != null) {
      reviewed = DateTime.tryParse(json['LastReviewed'].toString());
    }
    return QuestionProgress(
      questionId: json['QuestionId']?.toString() ?? '',
      rememberCount: (json['RememberCount'] is num)
          ? (json['RememberCount'] as num).toInt()
          : 0,
      practiceDue: json['PracticeDue'] != null
          ? (DateTime.tryParse(json['PracticeDue'].toString()) ?? DateTime.now())
          : DateTime.now(),
      lastReviewed: reviewed,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'QuestionId': questionId,
      'RememberCount': rememberCount,
      'PracticeDue': practiceDue.toIso8601String(),
    };
    if (lastReviewed != null) {
      map['LastReviewed'] = lastReviewed!.toIso8601String();
    }
    return map;
  }
}

class ProgressService {
  static final ProgressService _instance = ProgressService._internal();
  factory ProgressService() => _instance;
  ProgressService._internal();

  Map<String, QuestionProgress> _progressMap = {};
  Set<String> _knownQuestionIds = {};
  final List<String> _queuedQuestionsToLearn = [];

  final ValueNotifier<int> changeNotifier = ValueNotifier<int>(0);
  Directory? _overrideDir;

  /// The 11-step SRS ladder (Step 0 = new, Step 1..11 = 1d..365d, >11 = Mastered).
  final List<Duration> stepIntervals = const [
    Duration(days: 0), // Step 0
    Duration(days: 1), // Step 1
    Duration(days: 2), // Step 2
    Duration(days: 3), // Step 3
    Duration(days: 4), // Step 4
    Duration(days: 7), // Step 5 (1 week)
    Duration(days: 14), // Step 6 (2 weeks)
    Duration(days: 30), // Step 7 (1 month)
    Duration(days: 60), // Step 8 (2 months)
    Duration(days: 90), // Step 9 (3 months)
    Duration(days: 180), // Step 10 (6 months)
    Duration(days: 365), // Step 11 (1 year)
  ];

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

  @visibleForTesting
  Future<void> initWithDirectory(Directory dir) async {
    _overrideDir = dir;
    resetForTesting();
    await init();
  }

  @visibleForTesting
  void resetForTesting() {
    _progressMap.clear();
    _knownQuestionIds.clear();
    _queuedQuestionsToLearn.clear();
    changeNotifier.value++;
  }

  Future<void> init() async {
    await _loadProgress();
    await _loadKnownQuestions();
    await _loadToLearnQuestions();
    changeNotifier.value++;
  }

  Future<File> _file(String name) async {
    final dir = await _getAppDir();
    return File('$dir/$name');
  }

  Future<void> _loadProgress() async {
    try {
      final f = await _file('local_progress.json');
      if (await f.exists()) {
        final raw = json.decode(await f.readAsString());
        if (raw is Map) {
          _progressMap = {};
          raw.forEach((key, value) {
            if (value is Map) {
              final qp = QuestionProgress.fromJson(
                Map<String, dynamic>.from(value),
              );
              final id = qp.questionId.isNotEmpty ? qp.questionId : key.toString();
              _progressMap[id] = qp;
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading progress: $e');
    }
  }

  Future<void> _loadKnownQuestions() async {
    try {
      final f = await _file('local_known_questions.json');
      if (await f.exists()) {
        final raw = json.decode(await f.readAsString());
        if (raw is List) {
          _knownQuestionIds = raw.map((e) => e.toString()).toSet();
        }
      }
    } catch (e) {
      debugPrint('Error loading known questions: $e');
    }
  }

  Future<void> _loadToLearnQuestions() async {
    try {
      final f = await _file('local_to_learn.json');
      if (await f.exists()) {
        final raw = json.decode(await f.readAsString());
        if (raw is List) {
          _queuedQuestionsToLearn
            ..clear()
            ..addAll(raw.map((e) => e.toString()));
        }
      }
    } catch (e) {
      debugPrint('Error loading to-learn queue: $e');
    }
  }

  Future<void> _saveProgress() async {
    final f = await _file('local_progress.json');
    final map = <String, dynamic>{};
    _progressMap.forEach((k, v) => map[k] = v.toJson());
    await f.writeAsString(json.encode(map));
    SyncService().scheduleUpload();
  }

  Future<void> _saveKnownQuestions() async {
    final f = await _file('local_known_questions.json');
    await f.writeAsString(json.encode(_knownQuestionIds.toList()));
    SyncService().scheduleUpload();
  }

  Future<void> _saveToLearnQuestions() async {
    final f = await _file('local_to_learn.json');
    await f.writeAsString(json.encode(_queuedQuestionsToLearn));
    SyncService().scheduleUpload();
  }

  Map<String, dynamic> exportProgressMapJson() {
    final map = <String, dynamic>{};
    _progressMap.forEach((k, v) => map[k] = v.toJson());
    return map;
  }

  Future<void> mergeCloudProgress({
    required Map<String, dynamic> cloudProgress,
    required Set<String> cloudKnownIds,
    required List<String> cloudToLearnIds,
  }) async {
    // Mastered union
    _knownQuestionIds.addAll(cloudKnownIds);

    // Progress map: keep higher rememberCount / newer lastReviewed
    cloudProgress.forEach((key, value) {
      if (value is Map) {
        final cloudItem =
            QuestionProgress.fromJson(Map<String, dynamic>.from(value));
        final id =
            cloudItem.questionId.isNotEmpty ? cloudItem.questionId : key;
        if (_knownQuestionIds.contains(id)) return;
        final localItem = _progressMap[id];
        if (localItem == null) {
          _progressMap[id] = cloudItem;
        } else {
          final cloudTime = cloudItem.lastReviewed ?? DateTime(2000);
          final localTime = localItem.lastReviewed ?? DateTime(2000);
          if (cloudTime.isAfter(localTime) ||
              (cloudTime == localTime &&
                  cloudItem.rememberCount > localItem.rememberCount)) {
            _progressMap[id] = cloudItem;
          }
        }
      }
    });

    // To Learn union (excluding already known or in progress)
    for (final id in cloudToLearnIds) {
      if (!_knownQuestionIds.contains(id) &&
          !_progressMap.containsKey(id) &&
          !_queuedQuestionsToLearn.contains(id)) {
        _queuedQuestionsToLearn.add(id);
      }
    }
    _queuedQuestionsToLearn.removeWhere(
      (id) => _knownQuestionIds.contains(id) || _progressMap.containsKey(id),
    );

    final fProg = await _file('local_progress.json');
    await fProg.writeAsString(json.encode(exportProgressMapJson()));
    final fKnown = await _file('local_known_questions.json');
    await fKnown.writeAsString(json.encode(_knownQuestionIds.toList()));
    final fLearn = await _file('local_to_learn.json');
    await fLearn.writeAsString(json.encode(_queuedQuestionsToLearn));
    _notify();
  }

  void _notify() => changeNotifier.value++;

  bool isKnown(String questionId) => _knownQuestionIds.contains(questionId);

  bool isInLearningQueue(String questionId) =>
      _queuedQuestionsToLearn.contains(questionId);

  QuestionProgress? getProgress(String questionId) => _progressMap[questionId];

  List<String> get queuedQuestionsToLearn =>
      List.unmodifiable(_queuedQuestionsToLearn);

  Set<String> get knownQuestionIds => Set.unmodifiable(_knownQuestionIds);

  List<QuestionProgress> get dueQuestions {
    final now = DateTime.now();
    return _progressMap.values
        .where((p) => p.rememberCount <= 11 && !p.practiceDue.isAfter(now))
        .toList();
  }

  List<QuestionProgress> getDueQuestions({Set<String>? allowedQuestionIds}) {
    final allDue = dueQuestions;
    if (allowedQuestionIds == null) return allDue;
    return allDue
        .where((p) => allowedQuestionIds.contains(p.questionId))
        .toList();
  }

  List<String> getToLearnQueue({Set<String>? allowedQuestionIds}) {
    if (allowedQuestionIds == null) return queuedQuestionsToLearn;
    return _queuedQuestionsToLearn
        .where((id) => allowedQuestionIds.contains(id))
        .toList();
  }

  String getStatusLabel(String questionId) {
    if (_knownQuestionIds.contains(questionId)) return 'Mastered';
    if (_queuedQuestionsToLearn.contains(questionId)) return 'To Learn';
    final p = _progressMap[questionId];
    if (p != null) {
      if (!p.practiceDue.isAfter(DateTime.now())) {
        return 'Due (Step ${p.rememberCount})';
      }
      return 'Step ${p.rememberCount}';
    }
    return 'New';
  }

  Future<void> addToLearn(String questionId) async {
    if (_knownQuestionIds.contains(questionId) ||
        _progressMap.containsKey(questionId)) {
      return;
    }
    if (!_queuedQuestionsToLearn.contains(questionId)) {
      _queuedQuestionsToLearn.add(questionId);
      await _saveToLearnQuestions();
      _notify();
    }
  }

  Future<void> addManyToLearn(Iterable<String> questionIds) async {
    bool changed = false;
    for (final id in questionIds) {
      if (!_knownQuestionIds.contains(id) &&
          !_progressMap.containsKey(id) &&
          !_queuedQuestionsToLearn.contains(id)) {
        _queuedQuestionsToLearn.add(id);
        changed = true;
      }
    }
    if (changed) {
      await _saveToLearnQuestions();
      _notify();
    }
  }

  Future<void> removeFromLearn(String questionId) async {
    if (_queuedQuestionsToLearn.remove(questionId)) {
      await _saveToLearnQuestions();
      _notify();
    }
  }

  /// Graduates a question from LearningSessionScreen into SRS Step 1 (due in 1 day).
  Future<void> graduateFromLearningSession(String questionId) async {
    _queuedQuestionsToLearn.remove(questionId);
    _knownQuestionIds.remove(questionId);
    await _saveToLearnQuestions();
    await _saveKnownQuestions();

    if (!_progressMap.containsKey(questionId)) {
      _progressMap[questionId] = QuestionProgress(
        questionId: questionId,
        rememberCount: 1,
        practiceDue: DateTime.now().add(stepIntervals[1]),
        lastReviewed: DateTime.now(),
      );
      await _saveProgress();
    }
    _notify();
  }

  Future<void> markAsKnown(String questionId) async {
    _progressMap.remove(questionId);
    _queuedQuestionsToLearn.remove(questionId);
    _knownQuestionIds.add(questionId);
    await _saveProgress();
    await _saveToLearnQuestions();
    await _saveKnownQuestions();
    _notify();
  }

  Future<void> markAsToLearn(String questionId) async {
    _progressMap.remove(questionId);
    _knownQuestionIds.remove(questionId);
    if (!_queuedQuestionsToLearn.contains(questionId)) {
      _queuedQuestionsToLearn.add(questionId);
    }
    await _saveProgress();
    await _saveKnownQuestions();
    await _saveToLearnQuestions();
    _notify();
  }

  Future<void> recordReview(String questionId, bool isCorrect) async {
    var p = _progressMap[questionId];
    if (p == null) {
      p = QuestionProgress(
        questionId: questionId,
        rememberCount: 0,
        practiceDue: DateTime.now(),
        lastReviewed: DateTime.now(),
      );
      _progressMap[questionId] = p;
    }

    p.lastReviewed = DateTime.now();

    if (isCorrect) {
      if (p.rememberCount >= 11) {
        _progressMap.remove(questionId);
        _knownQuestionIds.add(questionId);
        await _saveKnownQuestions();
        await _saveProgress();
        _notify();
        return;
      } else {
        p.rememberCount++;
      }
    } else {
      final penaltyMode = SettingsService().reviewMistakePenalty;
      if (penaltyMode == 'oneStep') {
        if (p.rememberCount > 1) {
          p.rememberCount--;
        }
      } else {
        p.rememberCount = 1;
      }
    }

    if (p.rememberCount <= 11) {
      p.practiceDue = DateTime.now().add(stepIntervals[p.rememberCount]);
    }
    await _saveProgress();
    _notify();
  }

  Future<void> overrideReviewOutcome(
    String questionId,
    int initialStep,
    bool treatedAsCorrect,
  ) async {
    if (treatedAsCorrect) {
      if (initialStep >= 11) {
        _progressMap.remove(questionId);
        _knownQuestionIds.add(questionId);
        await _saveKnownQuestions();
        await _saveProgress();
        _notify();
        return;
      }
      _knownQuestionIds.remove(questionId);
      final newCount = (initialStep + 1).clamp(1, 11);
      _progressMap[questionId] = QuestionProgress(
        questionId: questionId,
        rememberCount: newCount,
        practiceDue: DateTime.now().add(stepIntervals[newCount]),
        lastReviewed: DateTime.now(),
      );
      await _saveKnownQuestions();
      await _saveProgress();
      _notify();
    } else {
      final wasKnown = _knownQuestionIds.remove(questionId);
      if (wasKnown) {
        await _saveKnownQuestions();
      }
      final penaltyMode = SettingsService().reviewMistakePenalty;
      final newCount = (penaltyMode == 'oneStep' && initialStep > 1)
          ? initialStep - 1
          : 1;
      _progressMap[questionId] = QuestionProgress(
        questionId: questionId,
        rememberCount: newCount,
        practiceDue: DateTime.now().add(stepIntervals[newCount]),
        lastReviewed: DateTime.now(),
      );
      await _saveProgress();
      _notify();
    }
  }

  Future<void> deleteProgressForQuestionIds(Iterable<String> ids) async {
    final idSet = ids.toSet();
    bool changed = false;
    for (final id in idSet) {
      if (_progressMap.remove(id) != null) changed = true;
      if (_knownQuestionIds.remove(id)) changed = true;
      if (_queuedQuestionsToLearn.remove(id)) changed = true;
    }
    if (changed) {
      await _saveProgress();
      await _saveKnownQuestions();
      await _saveToLearnQuestions();
      _notify();
    }
  }

  Future<void> resetAllProgress() async {
    _progressMap.clear();
    _knownQuestionIds.clear();
    _queuedQuestionsToLearn.clear();
    await _saveProgress();
    await _saveKnownQuestions();
    await _saveToLearnQuestions();
    _notify();
  }
}

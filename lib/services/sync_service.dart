import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/study_models.dart';
import 'course_repository_service.dart';
import 'progress_service.dart';

class SyncService {
  static final SyncService _instance = SyncService._internal();
  factory SyncService() => _instance;
  SyncService._internal();

  bool _initialized = false;
  StreamSubscription<User?>? _authSub;

  final ValueNotifier<bool> isSyncing = ValueNotifier(false);
  final ValueNotifier<DateTime?> lastSynced = ValueNotifier(null);
  final ValueNotifier<String?> lastError = ValueNotifier(null);
  final ValueNotifier<String> syncStatus = ValueNotifier('Idle');
  final List<String> logs = [];

  void init() {
    if (_initialized) return;
    _initialized = true;
    try {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
        if (user != null) {
          forceSyncDown();
        }
      });
    } catch (e) {
      addLog('Firebase auth listener unavailable (offline mode): $e');
    }
  }

  void dispose() {
    _authSub?.cancel();
  }

  void addLog(String message) {
    final time = DateTime.now().toIso8601String().substring(11, 19);
    logs.add('[$time] $message');
    if (logs.length > 60) logs.removeAt(0);
    debugPrint('SyncService: $message');
  }

  Future<bool> waitForSyncToComplete(Duration timeout) async {
    if (!isSyncing.value) return true;
    final stopwatch = Stopwatch()..start();
    while (isSyncing.value && stopwatch.elapsed < timeout) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    return !isSyncing.value;
  }

  bool get isLoggedIn {
    try {
      return FirebaseAuth.instance.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  bool get isFullySynced =>
      isLoggedIn && lastSynced.value != null && lastError.value == null;

  DocumentReference<Map<String, dynamic>> get _syncDoc {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Not logged in');
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('data')
        .doc('studyAnythingSync');
  }

  Future<void> forceSyncDown() async {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {
      return;
    }
    if (user == null) {
      lastError.value = 'Not signed in';
      addLog('Sync skipped: user not signed in.');
      return;
    }
    if (isSyncing.value) return;

    isSyncing.value = true;
    syncStatus.value = 'Syncing from Cloud...';
    addLog('Pulling sync data for ${user.uid}...');

    try {
      final snap = await _syncDoc
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));

      if (snap.exists && snap.data() != null) {
        final data = snap.data()!;
        await _mergeCloudData(data);
        addLog('Cloud data merged successfully.');
      } else {
        addLog('No cloud document yet; uploading local state...');
        await _uploadState();
      }

      lastSynced.value = DateTime.now();
      lastError.value = null;
      syncStatus.value = 'Synced';
    } catch (e) {
      lastError.value = e.toString();
      syncStatus.value = 'Error';
      addLog('Sync down failed: $e');
    } finally {
      isSyncing.value = false;
    }
  }

  Future<void> forceSyncUp() async {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {
      return;
    }
    if (user == null) {
      lastError.value = 'Not signed in';
      addLog('Upload skipped: user not signed in.');
      return;
    }
    if (isSyncing.value) return;

    isSyncing.value = true;
    syncStatus.value = 'Uploading to Cloud...';
    addLog('Uploading progress & courses...');

    try {
      await _uploadState();
      lastSynced.value = DateTime.now();
      lastError.value = null;
      syncStatus.value = 'Synced';
      addLog('Upload complete.');
    } catch (e) {
      lastError.value = e.toString();
      syncStatus.value = 'Error';
      addLog('Upload failed: $e');
    } finally {
      isSyncing.value = false;
    }
  }

  Future<void> scheduleUpload() async {
    if (!isLoggedIn || isSyncing.value) return;
    try {
      await _uploadState();
      lastSynced.value = DateTime.now();
      lastError.value = null;
    } catch (e) {
      addLog('Background upload failed: $e');
    }
  }

  Future<void> _uploadState() async {
    final progress = ProgressService();
    final repo = CourseRepositoryService();
    final payload = <String, dynamic>{
      'progressMap': progress.exportProgressMapJson(),
      'knownQuestionIds': progress.knownQuestionIds.toList(),
      'queuedQuestionsToLearn': progress.queuedQuestionsToLearn,
      'courses': repo.courses.map((c) => c.toJson()).toList(),
      'updatedAt': DateTime.now().toIso8601String(),
    };
    await _syncDoc.set(payload, SetOptions(merge: true));
  }

  Future<void> _mergeCloudData(Map<String, dynamic> data) async {
    final progress = ProgressService();
    final repo = CourseRepositoryService();

    // 1. Merge courses & questions (newer updatedAt wins for modified questions)
    final rawCourses = data['courses'] as List<dynamic>? ?? const [];
    final cloudCourses = <StudyCourse>[];
    for (final c in rawCourses) {
      if (c is Map) {
        cloudCourses.add(StudyCourse.fromJson(Map<String, dynamic>.from(c)));
      }
    }
    if (cloudCourses.isNotEmpty) {
      await repo.mergeCloudCourses(cloudCourses);
    }

    // 2. Merge SRS progress
    final rawProgress = data['progressMap'] as Map? ?? const {};
    final rawKnown = (data['knownQuestionIds'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toSet();
    final rawToLearn =
        (data['queuedQuestionsToLearn'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();

    await progress.mergeCloudProgress(
      cloudProgress: Map<String, dynamic>.from(rawProgress),
      cloudKnownIds: rawKnown,
      cloudToLearnIds: rawToLearn,
    );
  }
}

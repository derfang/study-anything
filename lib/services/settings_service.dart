import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/study_models.dart';

class SettingsService {
  static final SettingsService _instance = SettingsService._internal();
  factory SettingsService() => _instance;
  SettingsService._internal();

  SharedPreferences? _prefs;

  // Question type toggles
  bool enableFormulaTf = true;
  bool enableFormulaMcq = true;
  bool enableConceptMcq = true;
  bool enableStrategyMcq = true;
  bool enableShortRecall = true;
  bool enableGrandIdeaRecall = true;

  // Audio & SRS settings
  bool enableSoundEffects = true;
  String audioFocusMode = 'duck'; // 'duck' or 'pause'
  String reviewMistakePenalty = 'step1'; // 'step1' or 'oneStep'
  bool autoQueueImportedQuestions = true;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final prefs = _prefs!;

    enableFormulaTf = prefs.getBool('enableFormulaTf') ?? true;
    enableFormulaMcq = prefs.getBool('enableFormulaMcq') ?? true;
    enableConceptMcq = prefs.getBool('enableConceptMcq') ?? true;
    enableStrategyMcq = prefs.getBool('enableStrategyMcq') ?? true;
    enableShortRecall = prefs.getBool('enableShortRecall') ?? true;
    enableGrandIdeaRecall = prefs.getBool('enableGrandIdeaRecall') ?? true;

    enableSoundEffects = prefs.getBool('enableSoundEffects') ?? true;
    audioFocusMode = prefs.getString('audioFocusMode') ?? 'duck';
    reviewMistakePenalty = prefs.getString('reviewMistakePenalty') ?? 'step1';
    autoQueueImportedQuestions =
        prefs.getBool('autoQueueImportedQuestions') ?? true;

    updateGlobalAudioContext();
  }

  bool isQuestionTypeEnabled(QuestionType type) {
    switch (type) {
      case QuestionType.formulaTf:
        return enableFormulaTf;
      case QuestionType.formulaMcq:
        return enableFormulaMcq;
      case QuestionType.conceptMcq:
        return enableConceptMcq;
      case QuestionType.strategyMcq:
        return enableStrategyMcq;
      case QuestionType.shortRecall:
        return enableShortRecall;
      case QuestionType.grandIdeaRecall:
        return enableGrandIdeaRecall;
    }
  }

  Future<void> setQuestionTypeEnabled(QuestionType type, bool value) async {
    switch (type) {
      case QuestionType.formulaTf:
        enableFormulaTf = value;
        await _prefs?.setBool('enableFormulaTf', value);
      case QuestionType.formulaMcq:
        enableFormulaMcq = value;
        await _prefs?.setBool('enableFormulaMcq', value);
      case QuestionType.conceptMcq:
        enableConceptMcq = value;
        await _prefs?.setBool('enableConceptMcq', value);
      case QuestionType.strategyMcq:
        enableStrategyMcq = value;
        await _prefs?.setBool('enableStrategyMcq', value);
      case QuestionType.shortRecall:
        enableShortRecall = value;
        await _prefs?.setBool('enableShortRecall', value);
      case QuestionType.grandIdeaRecall:
        enableGrandIdeaRecall = value;
        await _prefs?.setBool('enableGrandIdeaRecall', value);
    }
  }

  Future<void> setSoundEffects(bool val) async {
    enableSoundEffects = val;
    await _prefs?.setBool('enableSoundEffects', val);
  }

  Future<void> setReviewMistakePenalty(String penalty) async {
    reviewMistakePenalty = penalty;
    await _prefs?.setString('reviewMistakePenalty', penalty);
  }

  Future<void> setAutoQueueImportedQuestions(bool val) async {
    autoQueueImportedQuestions = val;
    await _prefs?.setBool('autoQueueImportedQuestions', val);
  }

  Future<void> setAudioFocusMode(String mode) async {
    audioFocusMode = mode;
    await _prefs?.setString('audioFocusMode', mode);
    updateGlobalAudioContext();
  }

  void updateGlobalAudioContext() {
    final isDuck = audioFocusMode == 'duck';
    try {
      final audioContext = AudioContext(
        android: AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: false,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.assistanceSonification,
          audioFocus: isDuck
              ? AndroidAudioFocus.gainTransientMayDuck
              : AndroidAudioFocus.gainTransient,
        ),
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: isDuck ? {AVAudioSessionOptions.duckOthers} : {},
        ),
      );
      AudioPlayer.global.setAudioContext(audioContext);
    } catch (_) {
      // Ignore in headless unit tests where platform channels are unavailable.
    }
  }
}

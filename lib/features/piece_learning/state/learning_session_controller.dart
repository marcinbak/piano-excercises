import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_coordinator.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_helpers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_telemetry_session.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_tempo_coordinator.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';

export 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart'
    show LearningSessionKey, LearningSessionState;

/// Coordinates stage ladder loading, Wait/Tempo evaluation, MIDI pause, and coaching.
class LearningSessionController extends Notifier<LearningSessionState> {
  LearningSessionController(this.arg);

  final LearningSessionKey arg;

  final LearningScoreCache _scoreCache = LearningScoreCache();
  late LearningTelemetrySession _session;
  LearningPieceBundle? _bundle;
  StreamSubscription<PracticeEvaluationEvent>? _evalSub;
  ProviderSubscription<PracticeSessionState>? _practiceStateSub;
  ProviderSubscription<TempoPracticeState>? _tempoSub;
  int _lastHandledTempoRunId = 0;
  bool _isCompletingRun = false;
  int _generation = 0;

  @override
  LearningSessionState build() {
    _session = LearningTelemetrySession(
      routeId: arg.routeId,
      practiceClockMs: ref.watch(practiceClockMsProvider),
    );
    ref.listen<AsyncValue<LearningPieceBundle>>(
      learningPieceBundleProvider(arg.piece.id),
      (_, next) => Future<void>.microtask(() {
        if (ref.mounted) {
          _onBundleUpdate(next);
        }
      }),
    );
    ref.listen<AsyncValue<List<MidiDeviceInfo>>>(
      midiDevicesProvider,
      (_, next) => _onMidiDevicesUpdate(next),
    );
    ref.listen<bool>(
      practicePausedProvider,
      (_, _) => _session.syncTelemetryPaused(ref),
    );
    ref.listen<bool>(
      practicePlaybackPausedProvider(arg.routeId),
      (_, _) => _session.syncTelemetryPaused(ref),
    );
    ref.onDispose(_disposeResources);

    Future<void>.microtask(() {
      if (!ref.mounted) {
        return;
      }
      _onMidiDevicesUpdate(ref.read(midiDevicesProvider));
      _onBundleUpdate(ref.read(learningPieceBundleProvider(arg.piece.id)));
    });
    return LearningSessionState.loading(piece: arg.piece);
  }

  void retryLoad() {
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(isLoading: true, clearLoadError: true);
    ref.invalidate(learningPieceBundleProvider(arg.piece.id));
  }

  void setModalPaused(bool paused) {
    if (!ref.mounted || _session.modalPaused == paused) {
      return;
    }
    _session.modalPaused = paused;
    _session.syncRouteAndTelemetryPaused(ref);
  }

  Future<void> selectStage(LearningStage stage) async {
    await _transition(
      stage: stage,
      section: stage.sections.first,
      handScope: stage.handScope,
      whiteKeys: stage.keyMode == LearningKeyMode.naturalKey,
      clearHandOverride: true,
    );
  }

  Future<void> selectSection(LearningSection section) async {
    final stage = state.activeStage;
    if (stage == null) {
      return;
    }
    await _transition(
      stage: stage,
      section: section,
      handScope: state.activeHandScope,
      whiteKeys: state.whiteKeysEnabled,
    );
  }

  Future<void> setCustomMeasureBounds(int startIdx, int endIdx) async {
    final stage = state.activeStage;
    final score = state.activeScore;
    if (stage == null || score == null) {
      return;
    }
    final target = buildCustomLearningSection(
      stage: stage,
      score: score,
      startMeasureIndex: startIdx,
      endMeasureIndex: endIdx,
    );
    if (target != null) {
      await _transition(
        stage: stage,
        section: target,
        handScope: state.activeHandScope,
        whiteKeys: state.whiteKeysEnabled,
      );
    }
  }

  Future<void> setHandScope(LearningHandScope handScope) async {
    final stage = state.activeStage;
    final section = state.activeSection;
    if (stage == null || section == null) {
      return;
    }
    await _transition(
      stage: stage,
      section: section,
      handScope: handScope,
      whiteKeys: state.whiteKeysEnabled,
      explicitHandOverride: handScope,
    );
  }

  Future<void> setWhiteKeysEnabled(bool enabled) async {
    final stage = state.activeStage;
    final section = state.activeSection;
    if (stage == null || section == null) {
      return;
    }
    await _transition(
      stage: stage,
      section: section,
      handScope: state.activeHandScope,
      whiteKeys: enabled,
    );
  }

  Future<void> setLearningMode(LearningMode mode) => switchLearningModeFlow(
    ref,
    mode: mode,
    getState: () => state,
    setState: (next) => state = next,
    session: _session,
    onResetTelemetry: _resetTelemetryForCurrentScope,
  );

  Future<void> setTimingTolerance(TimingTolerancePreset preset) =>
      updateTempoToleranceFlow(
        ref,
        preset: preset,
        getState: () => state,
        setState: (next) => state = next,
      );

  Future<void> setTempoSpeedPercent(int speedPercent) => updateTempoSpeedFlow(
    ref,
    speedPercent: speedPercent,
    getState: () => state,
    setState: (next) => state = next,
  );

  Future<void> fallbackToWaitMode() async {
    if (!ref.mounted) return;
    final focusSection =
        state.pendingCoachResult?.targetSection ?? state.activeSection;
    final stage = state.activeStage;
    if (stage == null || focusSection == null) {
      await setLearningMode(LearningMode.wait);
      return;
    }
    await _transition(
      stage: stage,
      section: focusSection,
      handScope: state.activeHandScope,
      whiteKeys: state.whiteKeysEnabled,
      activeMode: LearningMode.wait,
      consecutiveTempoFailures: 0,
      clearPendingCoach: true,
    );
  }

  Future<void> applyCoachRecommendation({LearningHandScope? overrideHand}) =>
      applyLearningCoachFlow(
        ref,
        currentState: state,
        overrideHand: overrideHand,
        onFallbackToWaitMode: fallbackToWaitMode,
        onTransition:
            ({
              required LearningStage stage,
              required LearningSection section,
              required LearningHandScope handScope,
              required bool whiteKeys,
              LearningHandScope? explicitHandOverride,
              int? tempoSpeedPercent,
              int? consecutiveTempoFailures,
              bool clearHandOverride = false,
              bool clearPendingCoach = false,
            }) => _transition(
              stage: stage,
              section: section,
              handScope: handScope,
              whiteKeys: whiteKeys,
              explicitHandOverride: explicitHandOverride,
              tempoSpeedPercent: tempoSpeedPercent,
              consecutiveTempoFailures: consecutiveTempoFailures,
              clearHandOverride: clearHandOverride,
              clearPendingCoach: clearPendingCoach,
            ),
      );

  void retryCurrentSection() {
    if (!ref.mounted) return;
    _session.coachPaused = false;
    _session.pendingScopeCompletion = false;
    state = state.copyWith(clearPendingCoach: true);
    _session.syncRouteAndTelemetryPaused(ref);
    if (state.activeMode == LearningMode.tempo && state.tempoKey != null) {
      ref
          .read(tempoPracticeControllerProvider(state.tempoKey!).notifier)
          .startRun();
      return;
    }
    final key = state.practiceKey;
    if (key != null) {
      ref.read(piecePracticeControllerProvider(key).notifier).restart();
      _resetTelemetryForCurrentScope();
    }
  }

  Future<void> resetProgress() => runLearningResetProgressFlow(
    ref,
    getState: () => state,
    setState: (next) => state = next,
    onTransition:
        ({
          required LearningStage stage,
          required LearningSection section,
          required LearningHandScope handScope,
          required bool whiteKeys,
          LearningMode? activeMode,
          int? tempoSpeedPercent,
          int? consecutiveTempoFailures,
          bool clearHandOverride = false,
          bool clearWeakSection = false,
          bool clearPendingCoach = false,
          bool ignoreLock = false,
        }) => _transition(
          stage: stage,
          section: section,
          handScope: handScope,
          whiteKeys: whiteKeys,
          activeMode: activeMode,
          tempoSpeedPercent: tempoSpeedPercent,
          consecutiveTempoFailures: consecutiveTempoFailures,
          clearHandOverride: clearHandOverride,
          clearWeakSection: clearWeakSection,
          clearPendingCoach: clearPendingCoach,
          ignoreLock: ignoreLock,
        ),
  );

  void _onBundleUpdate(AsyncValue<LearningPieceBundle> asyncBundle) {
    if (!ref.mounted) return;
    if (asyncBundle.isLoading) {
      state = state.copyWith(isLoading: true, clearLoadError: true);
      return;
    }
    if (asyncBundle.hasError) {
      state = state.copyWith(
        isLoading: false,
        loadError: asyncBundle.error,
        clearPendingCoach: true,
      );
      return;
    }
    final bundle = asyncBundle.value;
    if (bundle != null) {
      unawaited(_initializeFromBundle(bundle));
    }
  }

  Future<void> _initializeFromBundle(LearningPieceBundle bundle) async {
    final generation = ++_generation;
    _bundle = bundle;
    try {
      final target = await loadLearningTargetFromBundle(
        ref,
        bundle: bundle,
        currentState: state,
      );
      if (!ref.mounted || generation != _generation || target == null) return;
      state = bindResolvedLearningTarget(
        ref,
        routeId: arg.routeId,
        target: target,
        scoreCache: _scoreCache,
        session: _session,
        onBindPracticeKey: _bindPracticeController,
        onBindTempoKey: _bindTempoController,
      );
    } catch (error) {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(isLoading: false, loadError: error);
      }
    }
  }

  Future<void> _transition({
    required LearningStage stage,
    required LearningSection section,
    required LearningHandScope handScope,
    required bool whiteKeys,
    LearningHandScope? explicitHandOverride,
    LearningMode? activeMode,
    TimingTolerancePreset? tempoTolerance,
    int? tempoSpeedPercent,
    int? consecutiveTempoFailures,
    bool clearHandOverride = false,
    bool clearWeakSection = false,
    bool clearPendingCoach = false,
    bool ignoreLock = false,
  }) => runLearningTransitionFlow(
    ref,
    routeId: arg.routeId,
    bundle: _bundle,
    getState: () => state,
    setState: (next) => state = next,
    scoreCache: _scoreCache,
    session: _session,
    onBindPracticeKey: _bindPracticeController,
    onBindTempoKey: _bindTempoController,
    stage: stage,
    section: section,
    handScope: handScope,
    whiteKeys: whiteKeys,
    explicitHandOverride: explicitHandOverride,
    activeMode: activeMode,
    tempoTolerance: tempoTolerance,
    tempoSpeedPercent: tempoSpeedPercent,
    consecutiveTempoFailures: consecutiveTempoFailures,
    clearHandOverride: clearHandOverride,
    clearWeakSection: clearWeakSection,
    clearPendingCoach: clearPendingCoach,
    ignoreLock: ignoreLock,
  );

  void _bindPracticeController(PracticeSessionKey practiceKey) {
    unawaited(_evalSub?.cancel());
    _practiceStateSub?.close();
    final ctrl = ref.read(
      piecePracticeControllerProvider(practiceKey).notifier,
    );
    _evalSub = ctrl.evaluationEvents.listen(_onEvaluationEvent);
    _practiceStateSub = ref.listen<PracticeSessionState>(
      piecePracticeControllerProvider(practiceKey),
      (prev, next) {
        if (!ref.mounted || state.activeMode != LearningMode.wait) {
          return;
        }
        _session.handlePracticeStateChange(
          prev,
          next,
          onCompleteScope: () => unawaited(_completeCurrentRun()),
          onResetTelemetry: _resetTelemetryForCurrentScope,
        );
      },
    );
  }

  void _bindTempoController(TempoSessionKey tempoKey) {
    _tempoSub?.close();
    _lastHandledTempoRunId = ref
        .read(tempoPracticeControllerProvider(tempoKey))
        .runId;
    _tempoSub = ref.listen<TempoPracticeState>(
      tempoPracticeControllerProvider(tempoKey),
      (_, next) {
        if (!ref.mounted ||
            !next.isEnabled ||
            next.status != TempoSessionStatus.completed ||
            next.lastSummary == null ||
            next.runId == _lastHandledTempoRunId) {
          return;
        }
        _lastHandledTempoRunId = next.runId;
        unawaited(_completeTempoRun(next.lastSummary!, next.speedPercent));
      },
    );
  }

  void _onEvaluationEvent(PracticeEvaluationEvent event) {
    final practiceKey = state.practiceKey;
    if (!ref.mounted ||
        practiceKey == null ||
        state.activeMode != LearningMode.wait) {
      return;
    }
    final completedNow = _session.recordWaitModeEvent(
      ref,
      event,
      practiceKey: practiceKey,
    );
    state = state.copyWith(
      wrongNotesCount: _session.telemetry.wrongNotesCount,
      stallsCount: _session.telemetry.stallsCount,
    );
    if (completedNow) {
      unawaited(_completeCurrentRun());
    }
  }

  Future<void> _completeCurrentRun() async {
    if (!ref.mounted || _isCompletingRun) {
      return;
    }
    _isCompletingRun = true;
    try {
      await runCompletedWaitFlow(
        ref,
        getState: () => state,
        setState: (next) => state = next,
        session: _session,
      );
    } finally {
      _isCompletingRun = false;
    }
  }

  Future<void> _completeTempoRun(
    TempoRunSummary runSummary,
    int speedPercent,
  ) async {
    if (!ref.mounted || _isCompletingRun) {
      return;
    }
    _isCompletingRun = true;
    try {
      await runCompletedTempoLoopFlow(
        ref,
        runSummary: runSummary,
        speedPercent: speedPercent,
        getState: () => state,
        setState: (next) => state = next,
        session: _session,
      );
    } finally {
      _isCompletingRun = false;
    }
  }

  void _onMidiDevicesUpdate(AsyncValue<List<MidiDeviceInfo>> asyncDevices) {
    if (!ref.mounted) {
      return;
    }
    final nextDisconnected = _session.handleMidiDevicesUpdate(
      ref,
      asyncDevices.value,
      currentDisconnectedState: state.isMidiDisconnected,
    );
    if (nextDisconnected != null) {
      state = state.copyWith(isMidiDisconnected: nextDisconnected);
    }
  }

  void _resetTelemetryForCurrentScope() {
    final key = state.practiceKey;
    final section = state.activeSection;
    if (key == null || section == null) {
      return;
    }
    final expected = _session.startForSection(
      ref,
      practiceKey: key,
      section: section,
      handScope: state.activeHandScope,
    );
    state = state.copyWith(
      wrongNotesCount: 0,
      stallsCount: 0,
      expectedSlicesCount: expected,
    );
  }

  void _disposeResources() {
    unawaited(_evalSub?.cancel());
    _evalSub = null;
    _practiceStateSub?.close();
    _practiceStateSub = null;
    _tempoSub?.close();
    _tempoSub = null;
  }
}

final learningSessionControllerProvider = NotifierProvider.autoDispose
    .family<
      LearningSessionController,
      LearningSessionState,
      LearningSessionKey
    >(LearningSessionController.new);

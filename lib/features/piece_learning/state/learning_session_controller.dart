import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_coordinator.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_helpers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_telemetry_session.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';

export 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart'
    show LearningSessionKey, LearningSessionState;

/// Coordinates stage ladder loading, Wait-Mode telemetry, MIDI disconnect pause, and coaching.
class LearningSessionController extends Notifier<LearningSessionState> {
  LearningSessionController(this.arg);

  final LearningSessionKey arg;

  final LearningScoreCache _scoreCache = LearningScoreCache();
  late LearningTelemetrySession _session;
  LearningPieceBundle? _bundle;
  StreamSubscription<PracticeEvaluationEvent>? _evalSub;
  ProviderSubscription<PracticeSessionState>? _practiceStateSub;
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

  Future<void> applyCoachRecommendation({
    LearningHandScope? overrideHand,
  }) async {
    final coach = state.pendingCoachResult;
    if (coach == null) {
      return;
    }
    final nextStage = coach.targetStage;
    final sameStage = nextStage.stageKey == state.activeStage?.stageKey;
    final nextWhiteKeys = sameStage
        ? state.whiteKeysEnabled
        : (nextStage.keyMode == LearningKeyMode.naturalKey);
    final nextHandScope =
        overrideHand ??
        (sameStage ? state.activeHandScope : nextStage.handScope);
    await _transition(
      stage: nextStage,
      section: coach.targetSection,
      handScope: nextHandScope,
      whiteKeys: nextWhiteKeys,
      explicitHandOverride:
          overrideHand ??
          (sameStage ? state.snapshot?.plan.handOverride : null),
      clearHandOverride: overrideHand == null && !sameStage,
      clearPendingCoach: true,
    );
  }

  void retryCurrentSection() {
    if (!ref.mounted) {
      return;
    }
    _session.coachPaused = false;
    _session.pendingScopeCompletion = false;
    state = state.copyWith(clearPendingCoach: true);
    _session.syncRouteAndTelemetryPaused(ref);
    final key = state.practiceKey;
    if (key != null) {
      ref.read(piecePracticeControllerProvider(key).notifier).restart();
      _resetTelemetryForCurrentScope();
    }
  }

  Future<void> resetProgress() async {
    final stages = state.stages;
    if (stages.isEmpty ||
        state.snapshot == null ||
        !ref.mounted ||
        state.isTransitioning) {
      return;
    }
    state = state.copyWith(isTransitioning: true);
    try {
      await ref
          .read(learningPlansProvider.notifier)
          .resetPieceProgress(state.piece.id);
      if (!ref.mounted) {
        return;
      }
      final fresh = await ref
          .read(learningRepositoryProvider)
          .getPlanForPiece(state.piece.id);
      if (!ref.mounted) {
        return;
      }
      if (fresh != null) {
        state = state.copyWith(snapshot: fresh);
      }
      final first = stages.first;
      await _transition(
        stage: first,
        section: first.sections.first,
        handScope: first.handScope,
        whiteKeys: first.keyMode == LearningKeyMode.naturalKey,
        clearHandOverride: true,
        clearWeakSection: true,
        clearPendingCoach: true,
        ignoreLock: true,
      );
    } on Object catch (error) {
      if (ref.mounted) {
        state = state.copyWith(loadError: error);
      }
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isTransitioning: false);
      }
    }
  }

  void _onBundleUpdate(AsyncValue<LearningPieceBundle> asyncBundle) {
    if (!ref.mounted) {
      return;
    }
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
      if (!ref.mounted || generation != _generation || target == null) {
        return;
      }
      state = bindResolvedLearningTarget(
        ref,
        routeId: arg.routeId,
        target: target,
        scoreCache: _scoreCache,
        session: _session,
        onBindPracticeKey: _bindPracticeController,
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
    bool clearHandOverride = false,
    bool clearWeakSection = false,
    bool clearPendingCoach = false,
    bool ignoreLock = false,
  }) async {
    final bundle = _bundle;
    if (bundle == null || !ref.mounted) {
      return;
    }
    if (!ignoreLock && state.isTransitioning) {
      return;
    }
    state = state.copyWith(isTransitioning: true);
    try {
      final target = await saveLearningTransitionTarget(
        ref,
        bundle: bundle,
        currentState: state,
        stage: stage,
        section: section,
        handScope: handScope,
        whiteKeys: whiteKeys,
        explicitHandOverride: explicitHandOverride,
        clearHandOverride: clearHandOverride,
        clearWeakSection: clearWeakSection,
      );
      if (!ref.mounted || target == null) {
        return;
      }
      state = bindResolvedLearningTarget(
        ref,
        routeId: arg.routeId,
        target: target,
        scoreCache: _scoreCache,
        session: _session,
        onBindPracticeKey: _bindPracticeController,
        clearPendingCoach: clearPendingCoach,
      );
    } on Object catch (error) {
      if (ref.mounted) {
        state = state.copyWith(loadError: error);
      }
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isTransitioning: false);
      }
    }
  }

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
        if (!ref.mounted) {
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

  void _onEvaluationEvent(PracticeEvaluationEvent event) {
    if (!ref.mounted || state.practiceKey == null) {
      return;
    }
    if (_session.awaitingInitialInput) {
      _session.awaitingInitialInput = false;
      _session.telemetry.setPaused(
        _session.isTelemetryPaused(ref),
        nowMs: event.timestampMs,
      );
    }
    _session.telemetry.recordSample(
      LearningStageMapper.toWaitModeSample(event),
    );
    state = state.copyWith(
      wrongNotesCount: _session.telemetry.wrongNotesCount,
      stallsCount: _session.telemetry.stallsCount,
    );
    if (event.completesScope) {
      _session.pendingScopeCompletion = true;
      if (!ref
          .read(piecePracticeControllerProvider(state.practiceKey!))
          .isShowingCorrect) {
        _session.pendingScopeCompletion = false;
        unawaited(_completeCurrentRun());
      }
    }
  }

  Future<void> _completeCurrentRun() async {
    final snapshot = state.snapshot;
    final stage = state.activeStage;
    final section = state.activeSection;
    if (!ref.mounted ||
        _isCompletingRun ||
        snapshot == null ||
        stage == null ||
        section == null) {
      return;
    }
    _isCompletingRun = true;
    try {
      final result = await persistCompletedWaitModeRun(
        ref,
        piece: state.piece,
        snapshot: snapshot,
        stage: stage,
        section: section,
        handScope: state.activeHandScope,
        stages: state.stages,
        summary: _session.telemetry.summarize(),
      );
      if (!ref.mounted) {
        return;
      }
      _session.coachPaused = true;
      state = state.copyWith(
        snapshot: result.snapshot,
        pendingCoachResult: result.coachResult,
      );
      _session.syncRouteAndTelemetryPaused(ref);
    } on Object catch (error) {
      if (ref.mounted) {
        _session.coachPaused = false;
        _session.pendingScopeCompletion = false;
        state = state.copyWith(loadError: error);
        _session.syncRouteAndTelemetryPaused(ref);
      }
    } finally {
      _isCompletingRun = false;
    }
  }

  void _onMidiDevicesUpdate(AsyncValue<List<MidiDeviceInfo>> asyncDevices) {
    final devices = asyncDevices.value;
    if (!ref.mounted || devices == null) {
      return;
    }
    if (devices.any((d) => d.isConnected)) {
      _session.sawConnectedMidiDevice = true;
      _session.awaitingInitialInput = false;
      if (_session.midiDisconnectedPaused || state.isMidiDisconnected) {
        _session.midiDisconnectedPaused = false;
        state = state.copyWith(isMidiDisconnected: false);
        _session.syncRouteAndTelemetryPaused(ref);
      } else {
        _session.syncTelemetryPaused(ref);
      }
      return;
    }
    if (_session.sawConnectedMidiDevice && !_session.midiDisconnectedPaused) {
      _session.midiDisconnectedPaused = true;
      state = state.copyWith(isMidiDisconnected: true);
      _session.syncRouteAndTelemetryPaused(ref);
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
  }
}

final learningSessionControllerProvider = NotifierProvider.autoDispose
    .family<
      LearningSessionController,
      LearningSessionState,
      LearningSessionKey
    >(LearningSessionController.new);

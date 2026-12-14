import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';

/// Encapsulates pause flags and [WaitModeTelemetry] coordination for one guided session.
final class LearningTelemetrySession {
  LearningTelemetrySession({
    required this.routeId,
    required this.practiceClockMs,
  });

  final int routeId;
  final int Function() practiceClockMs;
  final WaitModeTelemetry telemetry = WaitModeTelemetry();

  bool sawConnectedMidiDevice = false;
  bool awaitingInitialInput = true;
  bool modalPaused = false;
  bool midiDisconnectedPaused = false;
  bool coachPaused = false;
  bool pendingScopeCompletion = false;
  int sessionGeneration = 0;

  int bumpSessionGeneration() => ++sessionGeneration;

  bool isTelemetryPaused(Ref ref) =>
      awaitingInitialInput ||
      modalPaused ||
      midiDisconnectedPaused ||
      coachPaused ||
      ref.read(practicePausedProvider) ||
      ref.read(practicePlaybackPausedProvider(routeId));

  void syncRouteAndTelemetryPaused(Ref ref) {
    ref
        .read(practiceRoutePausedProvider(routeId).notifier)
        .setPaused(modalPaused || midiDisconnectedPaused || coachPaused);
    syncTelemetryPaused(ref);
  }

  void syncTelemetryPaused(Ref ref) {
    telemetry.setPaused(isTelemetryPaused(ref), nowMs: practiceClockMs());
  }

  /// Records one Wait-Mode evaluation event and returns whether scope completed immediately.
  bool recordWaitModeEvent(
    Ref ref,
    PracticeEvaluationEvent event, {
    required PracticeSessionKey practiceKey,
  }) {
    if (awaitingInitialInput) {
      awaitingInitialInput = false;
      telemetry.setPaused(isTelemetryPaused(ref), nowMs: event.timestampMs);
    }
    telemetry.recordSample(LearningStageMapper.toWaitModeSample(event));
    if (!event.completesScope) {
      return false;
    }
    pendingScopeCompletion = true;
    if (!ref
        .read(piecePracticeControllerProvider(practiceKey))
        .isShowingCorrect) {
      pendingScopeCompletion = false;
      return true;
    }
    return false;
  }

  /// Updates disconnect pause flags when connected BLE-MIDI devices change; returns `isMidiDisconnected` if changed.
  bool? handleMidiDevicesUpdate(
    Ref ref,
    List<MidiDeviceInfo>? devices, {
    required bool currentDisconnectedState,
  }) {
    if (devices == null) {
      return null;
    }
    if (devices.any((d) => d.isConnected)) {
      sawConnectedMidiDevice = true;
      awaitingInitialInput = false;
      if (midiDisconnectedPaused || currentDisconnectedState) {
        midiDisconnectedPaused = false;
        syncRouteAndTelemetryPaused(ref);
        return false;
      }
      syncTelemetryPaused(ref);
      return null;
    }
    if (sawConnectedMidiDevice && !midiDisconnectedPaused) {
      midiDisconnectedPaused = true;
      syncRouteAndTelemetryPaused(ref);
      return true;
    }
    return null;
  }

  int startForSection(
    Ref ref, {
    required PracticeSessionKey practiceKey,
    required LearningSection section,
    required LearningHandScope handScope,
  }) {
    final expected = LearningStageMapper.countPlayableSlicesInSection(
      practiceKey.score,
      LearningStageMapper.toHandMode(handScope),
      section,
    );
    final activeOrdinal = ref
        .read(piecePracticeControllerProvider(practiceKey))
        .activeSliceOrdinal;
    pendingScopeCompletion = false;
    telemetry.startRun(
      expectedSliceCount: expected,
      nowMs: practiceClockMs(),
      initialSliceOrdinal: activeOrdinal,
      paused: isTelemetryPaused(ref),
    );
    return expected;
  }

  void handlePracticeStateChange(
    PracticeSessionState? prev,
    PracticeSessionState next, {
    required void Function() onCompleteScope,
    required void Function() onResetTelemetry,
  }) {
    final restarted =
        next.restartCount > (prev?.restartCount ?? next.restartCount);
    if (restarted) {
      pendingScopeCompletion = false;
      onResetTelemetry();
      return;
    }
    final holdCompleted =
        next.completedHoldsCount >
        (prev?.completedHoldsCount ?? next.completedHoldsCount);
    if (pendingScopeCompletion && !next.isShowingCorrect) {
      pendingScopeCompletion = false;
      if (holdCompleted) {
        onCompleteScope();
        return;
      }
    }
    if (prev?.activeSliceOrdinal != next.activeSliceOrdinal &&
        !next.isShowingCorrect) {
      if (next.completedSlicesCount > (prev?.completedSlicesCount ?? 0) &&
          holdCompleted) {
        telemetry.onSliceActivated(
          next.activeSliceOrdinal,
          nowMs: practiceClockMs(),
        );
      } else if (next.completedSlicesCount == 0 &&
          (prev?.completedSlicesCount ?? 0) > 0) {
        onResetTelemetry();
      } else {
        telemetry.onCursorMoved(
          sliceOrdinal: next.activeSliceOrdinal,
          nowMs: practiceClockMs(),
        );
      }
    }
  }
}

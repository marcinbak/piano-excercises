import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/domain/measure_loop_range.dart';
import 'package:piano_exercises/features/piece_practice/domain/metronome_clock.dart';
import 'package:piano_exercises/features/piece_practice/domain/tempo_mode_evaluator.dart';
import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_score_providers.dart';
import 'package:piano_exercises/features/piece_practice/state/tempo_metronome_dispatcher.dart';
import 'package:piano_exercises/features/piece_practice/state/tempo_practice_state.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';

export 'package:piano_exercises/features/piece_practice/state/tempo_practice_state.dart'
    show TempoPracticeState, TempoSessionKey, TempoSessionStatus;

/// Orchestrates Tempo-Mode 1-measure count-in, metronome clicks, and onset evaluation.
class TempoPracticeController extends Notifier<TempoPracticeState> {
  TempoPracticeController(this.arg);

  final TempoSessionKey arg;

  late int Function() _clockMs;
  late Duration _tickInterval;
  late PracticePlaybackPausedNotifier _playbackPausedNotifier;
  late ActiveTempoOwnerSlot _ownerSlot;
  late TempoMetronomeDispatcher _audio;
  late MidiChordCoalescer _coalescer;
  final Object _ownerToken = Object();

  Timer? _tickTimer;
  MetronomeClock? _clock;
  TempoModeEvaluator? _evaluator;
  int _elapsedMs = 0;
  int _tickCount = 0;
  int _runStartClockMs = 0;
  int _lastTickClockMs = 0;
  bool _sawConnectedMidi = false;
  bool _midiDisconnected = false;
  bool _pausedFromActiveRun = false;
  bool _ownedWaitPause = false;
  bool _suppressHandModeRestart = false;

  @override
  TempoPracticeState build() {
    _clockMs = ref.watch(practiceClockMsProvider);
    _tickInterval = ref.watch(tempoPracticeTickIntervalProvider);
    _playbackPausedNotifier = ref.read(
      practicePlaybackPausedProvider(arg.routeId).notifier,
    );
    _ownerSlot = ref.watch(activeTempoSessionOwnerProvider(arg.routeId));
    _audio = TempoMetronomeDispatcher(
      clickSynth: ref.watch(metronomeClickSynthesizerProvider),
      pcmOutput: ref.watch(pcmAudioOutputProvider),
      midiSink: ref.watch(midiOutputSinkProvider),
    );
    _coalescer = MidiChordCoalescer(
      chordWindow: ref.watch(practiceChordWindowProvider),
      clockMs: _clockMs,
      onFlush: _onChordFlush,
    );
    _coalescer.setPaused(true);

    // Direct stream subscription prevents StreamProvider from coalescing rapid MIDI bursts.
    final noteSub = ref
        .watch(midiRepositoryProvider)
        .noteEventsStream
        .listen(_coalescer.onNoteEvent);

    ref.onDispose(() {
      _tickTimer?.cancel();
      _tickTimer = null;
      unawaited(noteSub.cancel());
      _coalescer.dispose();
      // Never flush shared audio or release Wait pause if a newer TempoSessionKey took ownership.
      if (identical(_ownerSlot.current, _ownerToken)) {
        _audio.flush(flushPcm: true, flushMidiClick: true);
        _ownerSlot.current = null;
        if (_ownedWaitPause) {
          final pauseNotifier = _playbackPausedNotifier;
          Future<void>.microtask(() => pauseNotifier.setPausedIfMounted(false));
        }
      }
    });

    _bindListeners();
    return TempoPracticeState.initial(tolerance: arg.defaultTolerance);
  }

  /// Updates [tolerance], [speedPercent], or [loopRange] before or during Tempo-Mode.
  void configure({
    TimingTolerance? tolerance,
    int? speedPercent,
    MeasureLoopRange? loopRange,
    bool updateLoopRange = false,
    bool startIfEnabled = false,
  }) {
    if (!ref.mounted) {
      return;
    }
    final clampedLoop = updateLoopRange
        ? loopRange?.clampToMeasureCount(arg.score.measures.length)
        : state.loopRange;
    final nextScale = speedPercent == null
        ? state.tempoScale
        : _scaleForPercent(speedPercent);
    state = state.copyWith(
      tolerance: tolerance ?? state.tolerance,
      tempoScale: nextScale,
      loopRange: clampedLoop,
      clearLoopRange: updateLoopRange && clampedLoop == null,
    );
    if (startIfEnabled && state.isEnabled) {
      startRun();
    }
  }

  /// Enables or disables Tempo-Mode (mutually exclusive with Wait-Mode).
  void setEnabled(bool enabled) {
    if (!ref.mounted) {
      return;
    }
    if (!enabled) {
      _haltTimersAndAudio(flushPcm: true, flushMidiClick: true);
      _pausedFromActiveRun = false;
      _coalescer.setPaused(true);
      _setWaitModePaused(false);
      state = state.copyWith(
        isEnabled: false,
        status: TempoSessionStatus.idle,
        clearCountIn: true,
        clearActiveSlice: true,
        sliceHitGrades: const <int, TimingHitGrade>{},
        clearWrongOverlay: true,
        isPausedByUser: false,
        clearSummary: true,
      );
      return;
    }
    if (state.isEnabled && state.status != TempoSessionStatus.idle) {
      return;
    }
    _setWaitModePaused(true);
    startRun();
  }

  /// Updates timing tolerance and restarts count-in when Tempo-Mode is active.
  void setTolerance(TimingTolerance tolerance) {
    if (!ref.mounted || state.tolerance == tolerance) {
      return;
    }
    state = state.copyWith(tolerance: tolerance);
    if (state.isEnabled) {
      startRun();
    }
  }

  /// Updates speed preset (`70`, `85`, `100`) and restarts count-in when active.
  void setSpeedPercent(int speedPercent) {
    if (!ref.mounted) {
      return;
    }
    final nextScale = _scaleForPercent(speedPercent);
    if ((state.tempoScale - nextScale).abs() < 0.001) {
      return;
    }
    state = state.copyWith(tempoScale: nextScale);
    if (state.isEnabled) {
      startRun();
    }
  }

  /// Updates active measure loop bounds and restarts count-in when active.
  void setLoopRange(MeasureLoopRange? range) {
    if (!ref.mounted) {
      return;
    }
    final clamped = range?.clampToMeasureCount(arg.score.measures.length);
    if (clamped == state.loopRange) {
      return;
    }
    state = state.copyWith(loopRange: clamped, clearLoopRange: clamped == null);
    if (state.isEnabled) {
      startRun();
    }
  }

  /// Pauses an active Tempo-Mode run (for example when starting ScorePlayback).
  void pauseForExternalAction() {
    if (!ref.mounted || !state.isEnabled) {
      return;
    }
    if (state.status == TempoSessionStatus.countingIn ||
        state.status == TempoSessionStatus.playing) {
      _pausedFromActiveRun = true;
      _haltTimersAndAudio(flushPcm: true, flushMidiClick: true);
      _coalescer.setPaused(true);
      state = state.copyWith(
        status: TempoSessionStatus.paused,
        clearCountIn: true,
        isPausedByUser: true,
      );
    }
  }

  /// Runs [action] without triggering an extra restart on `practiceHandModeProvider` change.
  void runWithoutHandModeRestart(void Function() action) {
    _suppressHandModeRestart = true;
    try {
      action();
    } finally {
      _suppressHandModeRestart = false;
    }
  }

  /// Starts or restarts a Tempo-Mode run from the 1-measure metronome count-in.
  void startRun() {
    if (!ref.mounted) {
      return;
    }
    _setWaitModePaused(true);
    _haltTimersAndAudio(flushPcm: true, flushMidiClick: true);

    final handMode = ref.read(practiceHandModeProvider);
    final clock = MetronomeClock.forScore(
      arg.score,
      loopRange: state.loopRange,
      tempoScale: state.tempoScale,
    );
    final evaluator = TempoModeEvaluator.forScore(
      score: arg.score,
      handMode: handMode,
      tolerance: state.tolerance,
      loopRange: state.loopRange,
      tempoScale: state.tempoScale,
      countInDurationMsOverride: clock.countInDurationMs,
    );
    if (!evaluator.hasTargets) {
      _clock = null;
      _evaluator = null;
      _pausedFromActiveRun = false;
      _coalescer.setPaused(true);
      state = state.noPlayableStart(effectiveBpm: clock.effectiveBpm);
      return;
    }

    _clock = clock;
    _evaluator = evaluator;
    _coalescer.resetActivePrompt();
    final firstTarget = evaluator.targets.first;
    if (_isExternallyPaused()) {
      _pausedFromActiveRun = true;
      _coalescer.setPaused(true);
      state = state.pausedAtStart(
        firstTarget: firstTarget,
        effectiveBpm: clock.effectiveBpm,
        isMidiDisconnected: _midiDisconnected,
      );
      return;
    }

    _beginCountInRun(clock, firstTarget);
  }

  void _beginCountInRun(MetronomeClock clock, TempoSliceTarget firstTarget) {
    _pausedFromActiveRun = false;
    _elapsedMs = 0;
    _tickCount = 0;
    _runStartClockMs = _clockMs();
    _lastTickClockMs = _runStartClockMs;
    _coalescer.setPaused(false);
    state = state.startingCountIn(
      clock: clock,
      firstTarget: firstTarget,
      initialBeat: clock.activeCountInBeatAt(0),
    );
    _emitDueBeats(0);
    _tickTimer = Timer.periodic(_tickInterval, (_) => _onTick());
  }

  void _bindListeners() {
    ref.listen<bool>(practicePausedProvider, (_, _) => _syncPauseState());
    ref.listen<bool>(
      practiceRoutePausedProvider(arg.routeId),
      (_, _) => _syncPauseState(),
    );
    ref.listen<AsyncValue<List<MidiDeviceInfo>>>(
      midiDevicesProvider,
      (_, next) => _onMidiDevicesUpdate(next),
      fireImmediately: true,
    );
    ref.listen<HandMode>(practiceHandModeProvider, (prev, next) {
      if (!_suppressHandModeRestart &&
          prev != next &&
          ref.mounted &&
          state.isEnabled) {
        startRun();
      }
    });
  }

  void _onMidiDevicesUpdate(AsyncValue<List<MidiDeviceInfo>> asyncDevices) {
    final devices = asyncDevices.value;
    if (!ref.mounted || devices == null) {
      return;
    }
    _coalescer.syncConnectedDevices(devices);
    final hasConnected = devices.any((d) => d.isConnected);
    if (hasConnected) {
      _sawConnectedMidi = true;
      if (_midiDisconnected) {
        _midiDisconnected = false;
        _syncPauseState();
      }
      return;
    }
    if (_sawConnectedMidi && !_midiDisconnected) {
      _midiDisconnected = true;
      _syncPauseState();
    }
  }

  void _syncPauseState() {
    if (!ref.mounted || !state.isEnabled) {
      return;
    }
    final externalPaused = _isExternallyPaused();
    if (externalPaused) {
      if (state.status == TempoSessionStatus.countingIn ||
          state.status == TempoSessionStatus.playing) {
        _pausedFromActiveRun = true;
        _haltTimersAndAudio(flushPcm: true, flushMidiClick: true);
        _coalescer.setPaused(true);
        state = state.copyWith(
          status: TempoSessionStatus.paused,
          clearCountIn: true,
          isMidiDisconnected: _midiDisconnected,
        );
      } else if (state.isMidiDisconnected != _midiDisconnected) {
        state = state.copyWith(isMidiDisconnected: _midiDisconnected);
      }
      return;
    }

    if (state.status == TempoSessionStatus.paused &&
        _pausedFromActiveRun &&
        !state.isPausedByUser) {
      _pausedFromActiveRun = false;
      startRun();
    } else if (state.isMidiDisconnected) {
      state = state.copyWith(isMidiDisconnected: false);
    }
  }

  void _onTick() {
    final clock = _clock;
    final evaluator = _evaluator;
    if (!ref.mounted ||
        !state.isEnabled ||
        clock == null ||
        evaluator == null) {
      return;
    }
    _tickCount += 1;
    final nowClock = _clockMs();
    final rawElapsed = nowClock - _runStartClockMs;
    final tickElapsed = _tickCount * _tickInterval.inMilliseconds;
    // Under FakeAsync widget tests, wall Stopwatch() lags far behind simulated timers.
    final nextElapsed = rawElapsed * 2 < tickElapsed ? tickElapsed : rawElapsed;
    _elapsedMs = math.max(_elapsedMs, nextElapsed);
    _lastTickClockMs = nowClock;

    _emitDueBeats(_elapsedMs);
    evaluator.advanceTo(_elapsedMs);
    _syncStateFromTimeline(clock, evaluator);
  }

  void _onChordFlush(MidiChordFlush flush) {
    final clock = _clock;
    final evaluator = _evaluator;
    if (!ref.mounted ||
        !state.isEnabled ||
        _coalescer.isPaused ||
        clock == null ||
        evaluator == null) {
      return;
    }
    final flushElapsedMs = math.max(
      0,
      _elapsedMs + (flush.startedAtMs - _lastTickClockMs),
    );
    final outcome = evaluator.onChordFlush(
      playedPitches: flush.batchNotes,
      flushElapsedMs: flushElapsedMs,
    );
    if (outcome.events.isNotEmpty) {
      _coalescer.resetActivePrompt();
    }
    final clearedByCleanHit =
        outcome.wrongStaffNotes.isEmpty &&
        outcome.events.any((e) => e.grade != TimingHitGrade.missed);
    _syncStateFromTimeline(
      clock,
      evaluator,
      wrongSliceIndex: outcome.wrongSliceIndex,
      wrongPlayedNotes: outcome.wrongStaffNotes,
      clearWrongOverlay: clearedByCleanHit,
    );
  }

  void _syncStateFromTimeline(
    MetronomeClock clock,
    TempoModeEvaluator evaluator, {
    int? wrongSliceIndex,
    List<StaffNote>? wrongPlayedNotes,
    bool clearWrongOverlay = false,
  }) {
    if (evaluator.isCompleted) {
      _haltTimersAndAudio(flushPcm: false, flushMidiClick: true);
      _coalescer.setPaused(true);
      state = state.completedRun(
        summary: evaluator.buildSummary(),
        wrongSliceIndex: wrongSliceIndex,
        wrongPlayedNotes: wrongPlayedNotes,
        clearWrongOverlay: clearWrongOverlay,
      );
      return;
    }

    state = state.syncedFromTimeline(
      countInBeat: clock.activeCountInBeatAt(_elapsedMs),
      playhead: evaluator.playheadAt(_elapsedMs),
      evaluator: evaluator,
      wrongSliceIndex: wrongSliceIndex,
      wrongPlayedNotes: wrongPlayedNotes,
      clearWrongOverlay: clearWrongOverlay,
    );
  }

  void _emitDueBeats(int elapsedMs) {
    final clock = _clock;
    if (clock == null) {
      return;
    }
    final due = clock.pollUpTo(elapsedMs);
    if (due.isEmpty) {
      return;
    }
    _audio.emitBeat(
      due.last,
      outputMode: ref.read(playbackOutputModeProvider),
      connectedDevices: ref.read(connectedMidiDevicesProvider),
    );
  }

  void _haltTimersAndAudio({
    required bool flushPcm,
    required bool flushMidiClick,
  }) {
    _tickTimer?.cancel();
    _tickTimer = null;
    if (identical(_ownerSlot.current, _ownerToken)) {
      _audio.flush(flushPcm: flushPcm, flushMidiClick: flushMidiClick);
    }
  }

  void _setWaitModePaused(bool paused) {
    _ownedWaitPause = paused;
    if (paused) {
      _ownerSlot.current = _ownerToken;
      _playbackPausedNotifier.setPausedIfMounted(true);
      return;
    }
    if (identical(_ownerSlot.current, _ownerToken)) {
      _ownerSlot.current = null;
      _playbackPausedNotifier.setPausedIfMounted(false);
    }
  }

  bool _isExternallyPaused() =>
      ref.read(practicePausedProvider) ||
      ref.read(practiceRoutePausedProvider(arg.routeId)) ||
      _midiDisconnected;

  static double _scaleForPercent(int percent) =>
      (percent / 100.0).clamp(0.5, 1.5);
}

final tempoPracticeControllerProvider = NotifierProvider.autoDispose
    .family<TempoPracticeController, TempoPracticeState, TempoSessionKey>(
      TempoPracticeController.new,
    );

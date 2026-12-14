import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_coach.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Transition target parameters bundled to keep coordinator signatures compact.
final class LearningTransitionRequest {
  const LearningTransitionRequest({
    required this.stage,
    required this.section,
    required this.handScope,
    required this.whiteKeys,
    this.explicitHandOverride,
    this.activeMode,
    this.tempoTolerance,
    this.tempoSpeedPercent,
    this.consecutiveTempoFailures,
    this.clearHandOverride = false,
    this.clearWeakSection = false,
    this.clearPendingCoach = false,
    this.ignoreLock = false,
  });

  final LearningStage stage;
  final LearningSection section;
  final LearningHandScope handScope;
  final bool whiteKeys;
  final LearningHandScope? explicitHandOverride;
  final LearningMode? activeMode;
  final TimingTolerancePreset? tempoTolerance;
  final int? tempoSpeedPercent;
  final int? consecutiveTempoFailures;
  final bool clearHandOverride;
  final bool clearWeakSection;
  final bool clearPendingCoach;
  final bool ignoreLock;
}

/// Family key scoping [LearningSessionController] to a catalog piece and route.
final class LearningSessionKey {
  const LearningSessionKey({required this.piece, required this.routeId});

  final Piece piece;
  final int routeId;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is LearningSessionKey &&
            other.piece.id == piece.id &&
            other.routeId == routeId);
  }

  @override
  int get hashCode => Object.hash(piece.id, routeId);
}

/// Immutable UI and practice coordination state for one guided learning session.
final class LearningSessionState {
  LearningSessionState({
    required this.piece,
    this.snapshot,
    List<LearningStage> stages = const <LearningStage>[],
    this.activeStage,
    this.activeSection,
    this.activeHandScope = LearningHandScope.both,
    this.whiteKeysEnabled = false,
    this.canToggleWhiteKeys = false,
    this.canSwitchHands = false,
    this.activeScore,
    this.practiceKey,
    this.tempoKey,
    this.activeMode = LearningMode.wait,
    this.tempoTolerance = TimingTolerancePreset.standard,
    this.tempoSpeedPercent = 100,
    this.tempoMastered = false,
    this.consecutiveTempoFailures = 0,
    this.isLoading = true,
    this.loadError,
    this.isMidiDisconnected = false,
    this.isTransitioning = false,
    this.wrongNotesCount = 0,
    this.stallsCount = 0,
    this.expectedSlicesCount = 0,
    this.pendingCoachResult,
  }) : stages = List<LearningStage>.unmodifiable(stages);

  factory LearningSessionState.loading({required Piece piece}) {
    return LearningSessionState(piece: piece, isLoading: true);
  }

  final Piece piece;
  final LearningPlanSnapshot? snapshot;
  final List<LearningStage> stages;
  final LearningStage? activeStage;
  final LearningSection? activeSection;
  final LearningHandScope activeHandScope;
  final bool whiteKeysEnabled;
  final bool canToggleWhiteKeys;
  final bool canSwitchHands;
  final Score? activeScore;
  final PracticeSessionKey? practiceKey;
  final TempoSessionKey? tempoKey;
  final LearningMode activeMode;
  final TimingTolerancePreset tempoTolerance;
  final int tempoSpeedPercent;
  final bool tempoMastered;
  final int consecutiveTempoFailures;
  final bool isLoading;
  final Object? loadError;
  final bool isMidiDisconnected;
  final bool isTransitioning;
  final int wrongNotesCount;
  final int stallsCount;
  final int expectedSlicesCount;
  final CoachEvaluationResult? pendingCoachResult;

  bool get showWaitModeFallback =>
      activeMode == LearningMode.tempo &&
      consecutiveTempoFailures >= TempoRampCoach.maxConsecutiveFailures;

  LearningSessionState copyWith({
    Piece? piece,
    LearningPlanSnapshot? snapshot,
    List<LearningStage>? stages,
    LearningStage? activeStage,
    LearningSection? activeSection,
    LearningHandScope? activeHandScope,
    bool? whiteKeysEnabled,
    bool? canToggleWhiteKeys,
    bool? canSwitchHands,
    Score? activeScore,
    PracticeSessionKey? practiceKey,
    TempoSessionKey? tempoKey,
    LearningMode? activeMode,
    TimingTolerancePreset? tempoTolerance,
    int? tempoSpeedPercent,
    bool? tempoMastered,
    int? consecutiveTempoFailures,
    bool? isLoading,
    Object? loadError,
    bool clearLoadError = false,
    bool? isMidiDisconnected,
    bool? isTransitioning,
    int? wrongNotesCount,
    int? stallsCount,
    int? expectedSlicesCount,
    CoachEvaluationResult? pendingCoachResult,
    bool clearPendingCoach = false,
  }) {
    return LearningSessionState(
      piece: piece ?? this.piece,
      snapshot: snapshot ?? this.snapshot,
      stages: stages ?? this.stages,
      activeStage: activeStage ?? this.activeStage,
      activeSection: activeSection ?? this.activeSection,
      activeHandScope: activeHandScope ?? this.activeHandScope,
      whiteKeysEnabled: whiteKeysEnabled ?? this.whiteKeysEnabled,
      canToggleWhiteKeys: canToggleWhiteKeys ?? this.canToggleWhiteKeys,
      canSwitchHands: canSwitchHands ?? this.canSwitchHands,
      activeScore: activeScore ?? this.activeScore,
      practiceKey: practiceKey ?? this.practiceKey,
      tempoKey: tempoKey ?? this.tempoKey,
      activeMode: activeMode ?? this.activeMode,
      tempoTolerance: tempoTolerance ?? this.tempoTolerance,
      tempoSpeedPercent: tempoSpeedPercent ?? this.tempoSpeedPercent,
      tempoMastered: tempoMastered ?? this.tempoMastered,
      consecutiveTempoFailures:
          consecutiveTempoFailures ?? this.consecutiveTempoFailures,
      isLoading: isLoading ?? this.isLoading,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      isMidiDisconnected: isMidiDisconnected ?? this.isMidiDisconnected,
      isTransitioning: isTransitioning ?? this.isTransitioning,
      wrongNotesCount: wrongNotesCount ?? this.wrongNotesCount,
      stallsCount: stallsCount ?? this.stallsCount,
      expectedSlicesCount: expectedSlicesCount ?? this.expectedSlicesCount,
      pendingCoachResult: clearPendingCoach
          ? null
          : (pendingCoachResult ?? this.pendingCoachResult),
    );
  }
}

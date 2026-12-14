import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';

/// Coaching action classification emitted at the end of a Wait-Mode run.
enum CoachActionKind {
  practiceWeakSection,
  repeatForMastery,
  advanceToNextSection,
  advanceToNextStage,
  pieceCompleted,
}

/// Ranked struggle span inside a completed run.
final class RankedSectionWeakness {
  const RankedSectionWeakness({
    required this.section,
    required this.wrongCount,
    required this.stallCount,
    required this.score,
  });

  final LearningSection section;
  final int wrongCount;
  final int stallCount;
  final double score;
}

/// Adaptive coaching output computed from a completed Wait-Mode run.
final class CoachEvaluationResult {
  CoachEvaluationResult({
    required this.actionKind,
    required this.headline,
    required this.message,
    required this.primaryActionLabel,
    required this.summary,
    required this.updatedMastery,
    required this.sectionJustMastered,
    required this.stageCompleted,
    required this.targetStage,
    required this.targetSection,
    this.suggestedHandScope,
    this.tempoDetails,
    List<RankedSectionWeakness> rankedWeaknesses =
        const <RankedSectionWeakness>[],
  }) : rankedWeaknesses = List<RankedSectionWeakness>.unmodifiable(
         rankedWeaknesses,
       );

  final CoachActionKind actionKind;
  final String headline;
  final String message;
  final String primaryActionLabel;
  final WaitModeRunSummary summary;
  final SectionMasteryRecord updatedMastery;
  final bool sectionJustMastered;
  final bool stageCompleted;
  final LearningStage targetStage;
  final LearningSection targetSection;
  final LearningHandScope? suggestedHandScope;
  final TempoCoachDetails? tempoDetails;
  final List<RankedSectionWeakness> rankedWeaknesses;
}

# Feature Spec: Guided Piece Learning (`piece-learning`)

- **Status:** `APPROVED`
- **UI Surface:** `yes`
- **Design Reference:** `pending ui-explore`
- **Product Alignment:** Extends [project-spec.md](../project-spec.md) sight-reading and score-practice loop from isolated note drills to structured, stage-by-stage repertoire mastery over BLE-MIDI.

## Problem & Outcome

- **User problem:** Beginners cannot jump straight into full polyphonic scores (e.g., *Ode to Joy*). Today they must manually toggle simplification, hand isolation, and measure loops with no persistent progress, no trouble-spot detection, and no rhythm feedback.
- **Observable outcome:** Users pick any piece from a dedicated `Learn` tab, progress through auto-generated difficulty stages and 4-bar sections, get automatic weak-section loop coaching (Wait-Mode pitch + hesitation, plus optional Tempo-Mode timing windows), and persist mastery across sessions.

## User Journeys

1. **`J1` — Start Learning a Piece (Auto-Generated Stage Ladder):** `Learn` tab → tap `Learn a Piece` → pick piece from Library → app builds a deterministic stage ladder across the piece's `ScoreVariant`s and PR `#19` `ScoreSimplificationOptions` (`Melody Only` → `Outline` → `Full`, splitting `RH` / `LH` / `Both` where both staves have notes, with optional `White Keys` first step when `fifths != 0`) → opens Stage 1 Section 1 in Wait-Mode.
2. **`J2` — Wait-Mode Diagnostic & Sectional Coaching:** User plays a section or full run in Wait-Mode → app logs per-measure wrong pitches and stall/hesitation duration (`>1500ms` per slice) → on run completion, coach ranks sections by error + hesitation score and prompts *"Practice Bars X–Y"* → activates `MeasureLoopRange` (and suggests single-hand isolation if error rate `>=30%`) → requires `2` consecutive clean passes (`>=90%` pitch accuracy, `<=1` stall) to mark section mastered → stitches adjacent sections (`1–4`, `5–8`, then `1–8`) until stage completes.
3. **`J3` — Optional Tempo-Mode Timing Evaluation:** User enables `Tempo Mode` on any stage or after clearing Wait-Mode → selects timing tolerance (`Relaxed ±180ms/±320ms`, `Standard ±110ms/±200ms`, `Strict ±60ms/±120ms`; default mapped from `DifficultyTier`) and speed (`70%` / `85%` / `100%`) → count-in (1 measure) plays via metronome → rolling playhead grades hits green/amber/red with a local resync window (`±1` slice) → weak bars trigger slower loop ramp (`70% → 85% → 100%`); 2 consecutive failed loops offer one-tap fallback to Wait-Mode.
4. **`J4` — Resume Active Learning:** `Learn` tab → top `Continue Learning` card shows active piece, current stage/section, mastery beads, and weak-section badge → single tap resumes exact stage, section loop, and mode (`Wait` or `Tempo`).
5. **`J5` — Manage Stage & Section Overrides:** Inside a learning session → user can manually skip/jump to any stage, adjust section bar boundaries, toggle `White Keys`, or switch `Wait` / `Tempo` without losing prior mastery records.

## 6-State Matrix

| State | Trigger / Condition | System & UI Behavior | User Recovery / Next Action |
|---|---|---|---|
| `default` | `>=1` active learning plan and BLE-MIDI connected | `Learn` tab shows `Continue Learning` hero card + active pieces list with stage progress beads; practice screen renders grand staff, stage pill, section chips, and `Wait`/`Tempo` toggle | Tap `Continue Learning` or play target chord on MIDI keyboard |
| `empty` | Zero active learning plans (or empty Library) | Centered musical icon, one-sentence prompt, and single primary CTA (`Choose Piece from Library` if Library non-empty, else `Import Score`) — no placeholder cards | Tap primary CTA to pick or import a `.mxl`/`.musicxml` score |
| `loading` | Async SQLite plan load or MusicXML parse (`>150ms`) | Reserved-height skeleton cards on `Learn` tab and reserved score viewport with inline `LinearProgressIndicator`; action buttons disabled against double-tap | Wait for load or tap back without corrupting state |
| `error` | Corrupt/missing stored score file or SQLite read/write failure | `status.error` tinted banner (`12%` opacity, `1dp` border) preserving current screen; never crashes or drops mastery | Tap `Retry`, re-import missing score, or `Remove from Learn` |
| `offline` | No internet connection | `not applicable — all score parsing, SQLite mastery storage, BLE-MIDI input, and PCM metronome/playback run 100% locally on device with zero network I/O` | Continue full offline practice normally |
| `edge` | BLE-MIDI disconnects mid-run; 1–3 bar short piece; single-staff piece; rapid double-tap on `Start`/`Next Stage`; variant deleted/edited in Library | Pause evaluation & metronome on MIDI drop with reconnect banner; clamp chunk size to piece length (`1` section); omit empty-hand stages; ignore duplicate taps via controller lock; re-anchor stale section ranges if measure count changed | Reconnect MIDI (resumes at current bar) or open updated stage cleanly |

## Data, Permissions & Architecture Boundaries

- **Modules affected (per [architecture.md](../architecture.md)):**
  - `lib/app/`: Add 4th tab `AppShellTab.learn` (`Drills`, `Learn`, `Library`, `Compose`) in [app_navigation_shell.dart](../../lib/app/app_navigation_shell.dart) with strict MIDI pause gating.
  - `lib/features/piece_learning/` *(new module)*: `domain/` (stage ladder builder, 4-bar phrase chunker, session telemetry, adaptive coach state machine, repository interface), `data/` (SQLite persistence), `state/` (Riverpod notifiers), `ui/` (`LearnHubScreen`, guided practice header/coach sheet, post-run summary).
  - `lib/features/piece_practice/`: Add pure-Dart `TempoModeEvaluator`, `TimingTolerance` (`relaxed`/`standard`/`strict`), and `MetronomeClock` in `domain/`; wire optional Tempo-Mode playhead & hit-grade overlays into `state/` and `ui/`.
  - Dependency direction: `app -> piece_learning -> {piece_practice, catalog, score_playback, midi} -> shared` (barrel-only cross-feature imports; zero cycles; pure-Dart `domain/`).
- **Authorization & trust boundaries:** Local single-user device data; imported MusicXML inputs already pass hardened `catalog` parser bounds; SQLite uses `PRAGMA foreign_keys = ON`.
- **Data invariants:**
  - At most one active `LearningPlan` per `pieceId` (idempotent create/resume).
  - Stage ladder is deterministic for a given `(Piece, Score)` and skips stages whose transform is a no-op (e.g., skip `White Keys` if already `C`/`Am`; skip `LH` if bass staff has zero notes).
  - Mastery is monotonic per `(variantId, stageKey, sectionKey)` unless user explicitly taps `Reset Progress`.
  - Mistake telemetry logs typed events (`expectedPitches`, `playedPitches`, `clef`, `hesitationMs`, `timingOffsetMs`, `measureIndex`) as a future read-only hook for dynamic drills.

## Explicit Feature Cuts (Out of Scope)

1. **Dynamic drill generation (`DrillsHubScreen` `"From Your Pieces"`)** — telemetry is logged in SQLite, but generating/launching custom drills from piece mistakes is deferred to a dedicated follow-up spec.
2. **Microphone / acoustic pitch detection** — evaluation uses BLE-MIDI Note On/Off input only.
3. **Cloud sync & multi-device accounts** — all learning plans and mastery stay local in SQLite.
4. **AI fingering or custom re-engraving** — stage simplification uses deterministic PR `#19` `ScoreSimplifier` + imported `ScoreVariant`s only.

## Acceptance Criteria

1. `[AC-1]` (`J1`, `default`) — `AppNavigationShell` exposes 4 tabs (`Drills`, `Learn`, `Library`, `Compose`) on both `NavigationBar` (`<600dp`) and `NavigationRail` (`>=600dp`), pausing MIDI input on inactive tabs.
2. `[AC-2]` (`J1`, `default`) — Starting a piece generates a deterministic stage ladder skipping no-op stages (no `White Keys` on C/Am, no empty-hand stages) and chunks measures into 4-bar phrases (or MusicXML double-barline boundaries).
3. `[AC-3]` (`J2`, `default`) — Completing a Wait-Mode run records per-measure pitch errors and hesitation (`>1500ms`), ranks the weakest section, and activates `MeasureLoopRange` on coach acceptance; `2` consecutive clean passes (`>=90%` accuracy, `<=1` stall) mark the section mastered and persist in SQLite.
4. `[AC-4]` (`J3`, `default`) — Enabling Tempo-Mode plays a 1-measure metronome count-in, grades note onsets against the selected tolerance (`Relaxed` / `Standard` / `Strict`), resyncs within `±1` slice after a single missed note, and offers Wait-Mode fallback after `2` failed loops.
5. `[AC-5]` (`J4`, `default`/`empty`) — `Learn` tab displays `Continue Learning` when `>=1` plan exists and renders the single-CTA empty state when zero plans exist.
6. `[AC-6]` (`J5`, `edge`/`error`) — Mid-run MIDI disconnect pauses evaluation/metronome without false errors; deleted/edited score variants clamp or reset invalid section bounds without crashing.
7. `[AC-7]` (`Architecture`) — `dart format --output=none --set-exit-if-changed .`, `flutter analyze --fatal-infos`, `python3 scripts/hotspots.py --repo . --check`, and `flutter test test packages/smufl_notation/test` all pass.

# Riverpod Pitfalls

## StreamProvider coalescing of rapid MIDI events

- **Symptom:** Simultaneous or rapid synchronous Note On/Off events drop when watched through `StreamProvider<MidiNoteEvent>`.
- **Root cause:** `StreamProvider` wraps emissions in `AsyncValue` and schedules rebuilds asynchronously, coalescing synchronous bursts into the latest value.
- **Fix:** Subscribe directly to `MidiRepository.noteEventsStream` inside `Notifier.build()` and cancel in `ref.onDispose()` ([drill_providers.dart](../../lib/features/drill/state/drill_providers.dart)).

## Synchronous provider state mutation during widget disposal

- **Symptom:** Updating Riverpod `state` or reading `ref` synchronously inside `State.dispose()` or `ref.onDispose()` throws a lifecycle error.
- **Root cause:** Flutter forbids provider notifications during tree teardown, and `ref.mounted` is false inside `ref.onDispose()`.
- **Fix:** Cache the notifier before `dispose()`, use plain teardown flags, and defer `state` updates via `Future<void>.microtask` with `ref.mounted` ([midi_providers.dart](../../lib/features/midi/state/midi_providers.dart), [midi_connection_screen.dart](../../lib/features/midi/ui/midi_connection_screen.dart)).

## Riverpod 3 automatic retry stalls deterministic file/parse errors

- **Symptom:** `FutureProvider.autoDispose` hangs on `AsyncLoading` for ~25s (and times out `.future` in unit tests) when a local file read or parse throws.
- **Root cause:** Riverpod 3 retries async provider errors with exponential backoff by default unless `retry` returns `null`, and `autoDispose` cancels un-listened `.future` reads with `ProviderDisposedException`.
- **Fix:** Pass `retry: (_, _) => null` on deterministic local `FutureProvider`s and keep an active `container.listen` subscription when testing `.future` errors ([piece_score_providers.dart](../../lib/features/piece_practice/state/piece_score_providers.dart)).

## Retaining `autoDispose` `Notifier` state across `AsyncLoading`

- **Symptom:** Mutating `practicePausedProvider` while an async screen is in `AsyncLoading` loses the written state next frame.
- **Root cause:** Riverpod disposes an `autoDispose` `Notifier` at end of frame when no mounted child watches it.
- **Fix:** Retain the provider with `ref.listen` in the host widget `build()` ([piece_score_screen.dart](../../lib/features/piece_practice/ui/piece_score_screen.dart)).

## Nested route pause gating via global `autoDispose` toggles

- **Symptom:** Pushing a second `PieceScoreScreen` or `ScoreEditorScreen` inherits or overwrites the parent route's paused state.
- **Root cause:** A single global `practicePausedProvider` or `scoreEditorPausedProvider` shares modal pause state across stacked routes.
- **Fix:** Isolate per-route pauses with `practiceRoutePausedProvider` ([piece_score_providers.dart](../../lib/features/piece_practice/state/piece_score_providers.dart)) and `scoreEditorSessionPausedProvider` ([score_editor_providers.dart](../../lib/features/score_editor/state/score_editor_providers.dart)).

## `AsyncValue.when` skips `loading` during provider refresh

- **Symptom:** Invalidating a family `FutureProvider` leaves listeners displaying stale data instead of entering loading state.
- **Root cause:** Riverpod 3 `AsyncValue.when` defaults `skipLoadingOnRefresh` to `true`, so reloads with prior data skip `loading`.
- **Fix:** Check `asyncValue.isLoading` explicitly or pass `skipLoadingOnRefresh: false` ([learning_session_controller.dart](../../lib/features/piece_learning/state/learning_session_controller.dart)).

## `autoDispose.family` disposal clobbering replacement key's shared state

- **Symptom:** Switching `TempoSessionKey` on a route stops the replacement session's audio and clears its Wait-Mode pause gate.
- **Root cause:** Riverpod runs the old family key's `ref.onDispose` after the replacement key mounts, flushing shared audio or resetting route state.
- **Fix:** Store an ownership token in [ActiveTempoOwnerSlot](../../lib/features/piece_practice/state/piece_score_providers.dart) and guard shared cleanup in `ref.onDispose` with `identical` ([tempo_practice_controller.dart](../../lib/features/piece_practice/state/tempo_practice_controller.dart)).

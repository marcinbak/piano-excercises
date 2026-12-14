import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/app_shell_chrome.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/drill/drill.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/progression/progression.dart';
import 'package:piano_exercises/features/score_editor/score_editor.dart';

export 'package:piano_exercises/app/app_shell_chrome.dart' show AppShellTab;

/// Responsive root shell switching between Drills, Learn, Library, and Compose with strict MIDI pause gating.
class AppNavigationShell extends ConsumerStatefulWidget {
  const AppNavigationShell({super.key, this.initialTab = AppShellTab.drill});

  final AppShellTab initialTab;

  @override
  ConsumerState<AppNavigationShell> createState() => _AppNavigationShellState();
}

class _AppNavigationShellState extends ConsumerState<AppNavigationShell> {
  late AppShellTab _selectedTab;
  int _modalPauseDepth = 0;
  bool _isRouteOpen = false;
  bool _isDrillSessionOpen = false;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    Future<void>.microtask(() {
      if (mounted) {
        _syncTabPauses();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Retain Compose tab draft and pause state across tab switches.
    ref.listen<bool>(scoreEditorPausedProvider, (_, _) {});
    ref.listen<ScoreEditorState>(
      scoreEditorControllerProvider(ScoreEditorSessionId.composeTab),
      (_, _) {},
    );

    final sharedMidiButton = MidiStatusActionButton(
      onBeforeOpen: _pauseBeforeModal,
      onAfterClose: _restoreAfterModal,
    );
    final content = switch (_selectedTab) {
      AppShellTab.drill => DrillsHubScreen(
        onOpenStage: (stageId) => unawaited(_openDrillSession(stageId)),
        appBarActions: <Widget>[sharedMidiButton],
      ),
      AppShellTab.learn => LearnHubScreen(
        onOpenPieceLearning: (piece) => unawaited(_openGuidedLearning(piece)),
        onOpenLibrary: () => _selectTab(AppShellTab.catalog.index),
        appBarActions: <Widget>[sharedMidiButton],
      ),
      AppShellTab.catalog => CatalogScreen(
        onSelectVariant: (piece, variant) =>
            unawaited(_openPieceScore(piece, variant)),
        onEditVariant: (piece, variant) =>
            unawaited(_openScoreEditor(piece, variant)),
        appBarActions: <Widget>[sharedMidiButton],
      ),
      AppShellTab.compose => ScoreEditorScreen(
        sessionId: ScoreEditorSessionId.composeTab,
        appBarActions: <Widget>[sharedMidiButton],
      ),
    };

    return AppShellChrome(
      selectedTab: _selectedTab,
      onDestinationSelected: _selectTab,
      body: content,
    );
  }

  void _selectTab(int index) {
    final nextTab = AppShellTab.values[index];
    if (nextTab == _selectedTab) {
      return;
    }
    setState(() => _selectedTab = nextTab);
    _syncTabPauses();
  }

  void _syncTabPauses() {
    if (!mounted) {
      return;
    }
    final modalBlocked = _modalPauseDepth > 0;
    ref
        .read(drillControllerProvider.notifier)
        .setPaused(modalBlocked || !_isDrillSessionOpen);
    ref
        .read(scoreEditorPausedProvider.notifier)
        .setPaused(
          modalBlocked ||
              _isRouteOpen ||
              _isDrillSessionOpen ||
              _selectedTab != AppShellTab.compose,
        );
  }

  void _pauseBeforeModal() {
    _modalPauseDepth += 1;
    _syncTabPauses();
  }

  void _restoreAfterModal() {
    if (_modalPauseDepth > 0) {
      _modalPauseDepth -= 1;
    }
    _syncTabPauses();
  }

  Future<void> _openDrillSession(StageId stageId) async {
    if (_modalPauseDepth > 0 || _isRouteOpen || _isDrillSessionOpen) {
      return;
    }
    _isDrillSessionOpen = true;
    ref.read(drillControllerProvider.notifier).beginSession();
    _syncTabPauses();
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const DrillScreen()),
      );
    } finally {
      _isDrillSessionOpen = false;
      _syncTabPauses();
    }
  }

  Future<void> _openPieceScore(Piece piece, ScoreVariant variant) async {
    if (_modalPauseDepth > 0 || _isRouteOpen || _isDrillSessionOpen) {
      return;
    }
    _isRouteOpen = true;
    _syncTabPauses();
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PieceScoreScreen(
            piece: piece,
            initialVariant: variant,
            onEditVariant: _pushScoreEditorRoute,
          ),
        ),
      );
    } finally {
      _isRouteOpen = false;
      _syncTabPauses();
    }
  }

  Future<void> _openGuidedLearning(Piece piece) async {
    if (_modalPauseDepth > 0 || _isRouteOpen || _isDrillSessionOpen) {
      return;
    }
    _isRouteOpen = true;
    _syncTabPauses();
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => GuidedPracticeScreen(piece: piece),
        ),
      );
    } finally {
      _isRouteOpen = false;
      _syncTabPauses();
    }
  }

  Future<void> _openScoreEditor(Piece piece, ScoreVariant variant) async {
    if (_modalPauseDepth > 0 || _isRouteOpen || _isDrillSessionOpen) {
      return;
    }
    _isRouteOpen = true;
    _syncTabPauses();
    try {
      await _pushScoreEditorRoute(piece, variant);
    } finally {
      _isRouteOpen = false;
      _syncTabPauses();
    }
  }

  Future<void> _pushScoreEditorRoute(Piece piece, ScoreVariant variant) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ScoreEditorScreen(
          sessionId: ScoreEditorSessionId('edit_${variant.id}'),
          initialPiece: piece,
          initialVariant: variant,
        ),
      ),
    );
  }
}

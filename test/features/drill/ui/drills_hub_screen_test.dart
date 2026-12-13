import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/theme/app_theme.dart';
import 'package:piano_exercises/features/drill/drill.dart';
import 'package:piano_exercises/features/progression/progression.dart';

void main() {
  testWidgets(
    'DrillsHubScreen renders curriculum stages, mastery beads, and optional piece drills',
    (tester) async {
      StageId? launchedStage;
      var dynamicTapped = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: DrillsHubScreen(
              onOpenStage: (stageId) => launchedStage = stageId,
              pieceDrills: <DynamicDrillItem>[
                DynamicDrillItem(
                  id: 'piece-1',
                  title: 'Prelude in C · LH Jumps',
                  subtitle: 'Measures 12–16',
                  completedCount: 4,
                  totalCount: 10,
                  isMastered: false,
                  onOpen: () => dynamicTapped = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Drills'), findsOneWidget);
      expect(find.text('FROM YOUR PIECES'), findsOneWidget);
      expect(find.text('SIGHT-READING CURRICULUM'), findsOneWidget);
      expect(find.text('Prelude in C · LH Jumps'), findsOneWidget);
      expect(find.byType(DrillProgressBeads), findsWidgets);

      for (var stage = 1; stage <= 4; stage += 1) {
        final finder = find.byKey(ValueKey<String>('drill-hub-stage-$stage'));
        await tester.scrollUntilVisible(finder, 150);
        expect(finder, findsOneWidget);
      }

      final dynamicFinder = find.byKey(
        const ValueKey<String>('drill-hub-dynamic-piece-1'),
      );
      await tester.drag(
        find.byKey(const ValueKey<String>('drills-hub-list')),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      await tester.tap(dynamicFinder);
      expect(dynamicTapped, isTrue);

      final stage3Finder = find.byKey(
        const ValueKey<String>('drill-hub-stage-3'),
      );
      await tester.scrollUntilVisible(stage3Finder, 150);
      await tester.tap(stage3Finder);
      expect(launchedStage, StageId.stage3);
    },
  );
}

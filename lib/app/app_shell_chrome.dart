import 'package:material_ui/material_ui.dart';

/// Top-level navigation destinations in [AppNavigationShell].
enum AppShellTab { drill, learn, catalog, compose }

/// Descriptor for a top-level shell destination shared across bar and rail layouts.
final class _AppShellDestinationSpec {
  const _AppShellDestinationSpec({
    required this.tab,
    required this.keyName,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final AppShellTab tab;
  final String keyName;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const List<_AppShellDestinationSpec> _destinations = <_AppShellDestinationSpec>[
  _AppShellDestinationSpec(
    tab: AppShellTab.drill,
    keyName: 'shell_nav_drill',
    label: 'Drills',
    icon: Icons.music_note_outlined,
    selectedIcon: Icons.music_note,
  ),
  _AppShellDestinationSpec(
    tab: AppShellTab.learn,
    keyName: 'shell_nav_learn',
    label: 'Learn',
    icon: Icons.school_outlined,
    selectedIcon: Icons.school,
  ),
  _AppShellDestinationSpec(
    tab: AppShellTab.catalog,
    keyName: 'shell_nav_catalog',
    label: 'Library',
    icon: Icons.library_music_outlined,
    selectedIcon: Icons.library_music,
  ),
  _AppShellDestinationSpec(
    tab: AppShellTab.compose,
    keyName: 'shell_nav_compose',
    label: 'Compose',
    icon: Icons.edit_note_outlined,
    selectedIcon: Icons.edit_note,
  ),
];

/// Responsive navigation chrome switching between bottom [NavigationBar] and [NavigationRail].
class AppShellChrome extends StatelessWidget {
  const AppShellChrome({
    super.key,
    required this.selectedTab,
    required this.onDestinationSelected,
    required this.body,
  });

  final AppShellTab selectedTab;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return _MobileShellScaffold(
            selectedIndex: selectedTab.index,
            onDestinationSelected: onDestinationSelected,
            body: body,
          );
        }
        return _TabletShellScaffold(
          selectedIndex: selectedTab.index,
          onDestinationSelected: onDestinationSelected,
          body: body,
        );
      },
    );
  }
}

class _MobileShellScaffold extends StatelessWidget {
  const _MobileShellScaffold({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: body,
      bottomNavigationBar: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: onDestinationSelected,
          destinations: <NavigationDestination>[
            for (final dest in _destinations)
              NavigationDestination(
                key: ValueKey<String>(dest.keyName),
                icon: Icon(dest.icon),
                selectedIcon: Icon(dest.selectedIcon),
                label: dest.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _TabletShellScaffold extends StatelessWidget {
  const _TabletShellScaffold({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: <Widget>[
          SafeArea(
            right: false,
            child: NavigationRail(
              selectedIndex: selectedIndex,
              onDestinationSelected: onDestinationSelected,
              labelType: NavigationRailLabelType.all,
              destinations: <NavigationRailDestination>[
                for (final dest in _destinations)
                  NavigationRailDestination(
                    icon: Icon(dest.icon),
                    selectedIcon: Icon(dest.selectedIcon),
                    label: Text(
                      dest.label,
                      key: ValueKey<String>(dest.keyName),
                    ),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: Directionality.of(context) == TextDirection.ltr,
              removeRight: Directionality.of(context) == TextDirection.rtl,
              child: body,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/account_button.dart';
import '../widgets/common.dart';
import '../widgets/sketch.dart';
import '../widgets/sketch_nav.dart';
import 'browse_screen.dart';
import 'home_screen.dart';
import 'pantry_screen.dart';
import 'saved_screen.dart';

const _destinations = [
  SketchDestination('Home', SketchGlyph.home),
  SketchDestination('Browse', SketchGlyph.search),
  SketchDestination('Saved', SketchGlyph.bookmark),
  SketchDestination('Pantry', SketchGlyph.pantry),
];

/// Top-level navigation: bottom bar on phones, side rail from 840px.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final index = state.tab.index;
    // Tapping the tab you are on scrolls it back to the top.
    void select(int i) =>
        i == index ? state.reselect() : state.goTo(AppTab.values[i]);

    final width = MediaQuery.sizeOf(context).width;
    // System back returns to Home first, and only leaves the app from there.
    final onHome = state.tab == AppTab.home;
    final pages = PopScope(
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) state.goTo(AppTab.home);
      },
      child: const IndexedStackPages(),
    );

    if (width < Breakpoints.expanded) {
      return AppPage(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ContentWidth(child: OfflineNote(offline: state.offline)),
              Expanded(child: pages),
            ],
          ),
        ),
        bottomNavigationBar: SketchNavBar(
          destinations: _destinations,
          selectedIndex: index,
          onSelected: select,
        ),
      );
    }

    final extended = width >= Breakpoints.large;
    return AppPage(
      body: SafeArea(
        child: Row(
          children: [
            SketchNavRail(
              destinations: _destinations,
              selectedIndex: index,
              onSelected: select,
              extended: extended,
              trailing: extended
                  ? const AccountButton(key: Key('rail-account'), label: true)
                  : const AccountButton(key: Key('rail-account')),
            ),
            Expanded(
              child: Column(
                children: [
                  ContentWidth(child: OfflineNote(offline: state.offline)),
                  Expanded(child: pages),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps every tab alive so scroll position and loaded data survive
/// switching tabs.
class IndexedStackPages extends StatelessWidget {
  const IndexedStackPages({super.key});

  @override
  Widget build(BuildContext context) {
    final index = AppScope.of(context).tab.index;
    return IndexedStack(
      index: index,
      children: [
        for (var i = 0; i < AppTab.values.length; i++)
          TickerMode(
            enabled: i == index,
            // Photos on hidden tabs must not take part in hero flights.
            child: HeroMode(
              enabled: i == index,
              child: ExcludeFocus(
                excluding: i != index,
                child: switch (AppTab.values[i]) {
                  AppTab.home => const HomeScreen(),
                  AppTab.browse => const BrowseScreen(),
                  AppTab.saved => const SavedScreen(),
                  AppTab.pantry => const PantryScreen(),
                },
              ),
            ),
          ),
      ],
    );
  }
}

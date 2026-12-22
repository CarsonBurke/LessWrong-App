import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/view/tab_reselection.dart';
import 'package:lesswrong_app/inbox/cubit/unread_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// The frame around the main tabs: a bar along the bottom on phones, and a
/// rail down the side where there is room.
class AppShell extends StatefulWidget {
  const AppShell(this.shell, {super.key});

  final StatefulNavigationShell shell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _railBreakpoint = 720.0;

  final _reselections = StreamController<int>.broadcast();

  void _select(int index) {
    if (index == widget.shell.currentIndex) {
      _reselections.add(index);
    } else {
      HapticFeedback.selectionClick().ignore();
      widget.shell.goBranch(index);
    }
  }

  @override
  void dispose() {
    unawaited(_reselections.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final unread = context.watch<UnreadCubit>().state;
    final index = widget.shell.currentIndex;
    final tabs = [
      (Icons.article_outlined, Icons.article_rounded, l10n.tabHome),
      (Icons.forum_outlined, Icons.forum_rounded, l10n.tabDiscuss),
      (Icons.explore_outlined, Icons.explore_rounded, l10n.tabExplore),
      (Icons.inbox_outlined, Icons.inbox_rounded, l10n.tabInbox),
      (Icons.person_outline_rounded, Icons.person_rounded, l10n.tabYou),
    ];
    Widget icon(int tab, IconData data) => Badge(
      isLabelVisible: tab == 3 && unread > 0,
      label: Text(unread > 99 ? '99+' : '$unread'),
      child: Icon(data),
    );

    final body = TabReselection(
      taps: _reselections.stream,
      child: widget.shell,
    );
    final isWide = MediaQuery.sizeOf(context).width >= _railBreakpoint;
    return PopScope(
      // Back leads home before it leads out.
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.shell.goBranch(0);
      },
      child: Scaffold(
        body: isWide
            ? Row(
                children: [
                  SafeArea(
                    right: false,
                    child: NavigationRail(
                      selectedIndex: index,
                      labelType: NavigationRailLabelType.all,
                      groupAlignment: -0.8,
                      onDestinationSelected: _select,
                      destinations: [
                        for (final (tab, (outlined, filled, label))
                            in tabs.indexed)
                          NavigationRailDestination(
                            icon: icon(tab, outlined),
                            selectedIcon: icon(tab, filled),
                            label: Text(label),
                          ),
                      ],
                    ),
                  ),
                  const VerticalDivider(),
                  Expanded(child: body),
                ],
              )
            : body,
        bottomNavigationBar: isWide
            ? null
            : NavigationBar(
                selectedIndex: index,
                onDestinationSelected: _select,
                destinations: [
                  for (final (tab, (outlined, filled, label)) in tabs.indexed)
                    NavigationDestination(
                      icon: icon(tab, outlined),
                      selectedIcon: icon(tab, filled),
                      label: label,
                    ),
                ],
              ),
      ),
    );
  }
}

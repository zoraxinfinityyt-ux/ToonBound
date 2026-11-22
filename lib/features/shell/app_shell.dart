import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';

class _Dest {
  const _Dest(this._label, this.icon, this.activeIcon, this.jp);
  final String Function(AppLocalizations) _label;
  String get label => _label(tr);
  final IconData icon;
  final IconData activeIcon;
  final String jp;
}

String _home(AppLocalizations l) => l.navHome;
String _discover(AppLocalizations l) => l.navDiscover;
String _library(AppLocalizations l) => l.navLibrary;
String _community(AppLocalizations l) => l.navCommunity;
String _profile(AppLocalizations l) => l.navProfile;

const _dests = [
  _Dest(_home, Icons.home_outlined, Icons.home_rounded, '家'),
  _Dest(_discover, Icons.explore_outlined, Icons.explore, '探'),
  _Dest(_library, Icons.collections_bookmark_outlined, Icons.collections_bookmark, '棚'),
  _Dest(_community, Icons.forum_outlined, Icons.forum, '話'),
  _Dest(_profile, Icons.person_outline_rounded, Icons.person_rounded, '我'),
];

/// Bottom bar on phones, side rail on tablets/desktop. Branch state is
/// preserved by the IndexedStack inside [StatefulNavigationShell].
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _go(int i) {
    HapticFeedback.selectionClick();
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = Breakpoints.isWide(context);
    if (wide) {
      return Scaffold(
        body: Row(children: [
          _SideRail(index: shell.currentIndex, onTap: _go),
          VerticalDivider(width: 1, color: context.mv.line),
          Expanded(child: shell),
        ]),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: _BottomBar(index: shell.currentIndex, onTap: _go),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return DecoratedBox(
      decoration: BoxDecoration(color: c.bg, border: Border(top: BorderSide(color: c.line))),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(children: [
            for (var i = 0; i < _dests.length; i++)
              Expanded(child: _BarItem(dest: _dests[i], selected: i == index, onTap: () => onTap(i))),
          ]),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({required this.dest, required this.selected, required this.onTap});
  final _Dest dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Semantics(
      selected: selected,
      button: true,
      label: dest.label,
      child: InkWell(
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedContainer(
            duration: Motion.base,
            curve: Motion.curve,
            width: selected ? 22 : 0,
            height: 3,
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(color: c.accent, borderRadius: Radii.r4),
          ),
          AnimatedSwitcher(
            duration: Motion.fast,
            child: Icon(selected ? dest.activeIcon : dest.icon,
                key: ValueKey(selected), size: 23, color: selected ? c.ink : c.inkFaint),
          ),
          const SizedBox(height: 3),
          Text(dest.label,
              style: context.text.labelSmall?.copyWith(
                color: selected ? c.ink : c.inkFaint,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 10.5,
              )),
        ]),
      ),
    );
  }
}

class _SideRail extends StatelessWidget {
  const _SideRail({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final extended = Breakpoints.isDesktop(context);
    return Container(
      width: extended ? 220 : 84,
      color: c.bg,
      child: SafeArea(
        child: Column(crossAxisAlignment: extended ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(extended ? 24 : 0, 24, 0, 28),
            child: const BrandMark(),
          ),
          for (var i = 0; i < _dests.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              child: _RailItem(dest: _dests[i], selected: i == index, extended: extended, onTap: () => onTap(i)),
            ),
        ]),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.dest, required this.selected, required this.extended, required this.onTap});
  final _Dest dest;
  final bool selected;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Material(
      color: selected ? c.surfaceHigh : Colors.transparent,
      borderRadius: Radii.r6,
      child: InkWell(
        borderRadius: Radii.r6,
        onTap: onTap,
        child: Container(
          height: 48,
          width: extended ? double.infinity : 56,
          padding: EdgeInsets.symmetric(horizontal: extended ? 14 : 0),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: selected ? c.accent : Colors.transparent, width: 3)),
          ),
          child: Row(mainAxisAlignment: extended ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
            Icon(selected ? dest.activeIcon : dest.icon, color: selected ? c.ink : c.inkMuted, size: 22),
            if (extended) ...[
              const SizedBox(width: 14),
              Text(dest.label, style: context.text.titleSmall?.copyWith(color: selected ? c.ink : c.inkMuted)),
              const Spacer(),
              Text(dest.jp, style: MvType.native(selected ? c.accent : c.inkFaint, size: 12)),
            ],
          ]),
        ),
      ),
    );
  }
}

/// The ToonBound wordmark: a vermilion hanko seal + condensed wordmark.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 30, this.showWord = true});
  final double size;
  final bool showWord;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final wide = Breakpoints.isDesktop(context) || !Breakpoints.isWide(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: c.accent, borderRadius: Radii.r4),
        alignment: Alignment.center,
        child: Text('漫', style: MvType.native(c.onAccent, size: size * 0.6).copyWith(fontWeight: FontWeight.w900, height: 1)),
      ),
      if (showWord && wide) ...[
        const SizedBox(width: 10),
        Text('TOONBOUND', style: MvType.display(c.ink, size: size * 0.72).copyWith(letterSpacing: 1.6)),
      ],
    ]);
  }
}

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, required this.path});
  final String path;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          title: 'Page not found',
          message: "We couldn't find $path.",
          glyph: '迷',
          actionLabel: 'Go home',
          onAction: () => context.go('/'),
        ),
      );
}

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sentio_b2b_app/config/theme.dart';

/// Barra inferior del programa de empresas: Inicio · Diario · Herramientas · Yo.
class B2BShell extends StatelessWidget {
  final Widget child;
  const B2BShell({super.key, required this.child});

  int _index(BuildContext context) {
    final p = GoRouterState.of(context).uri.path;
    if (p.startsWith('/journal')) return 1;
    if (p.startsWith('/tools') || p.startsWith('/tool/') || p.startsWith('/routine/')) return 2;
    if (p == '/profile') return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final index = _index(context);
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: SentioColors.background,
      body: Stack(children: [
        Positioned.fill(child: child),
        Positioned(left: 16, right: 16, bottom: bottom > 0 ? bottom : 16, child: _NavBar(index: index)),
        Positioned(right: 20, bottom: bottom + 92, child: _CrisisButton(onTap: () => context.push('/crisis'))),
      ]),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String path;
  final Color color;
  const _NavItem(this.icon, this.activeIcon, this.label, this.path, this.color);
}

class _NavBar extends StatelessWidget {
  final int index;
  const _NavBar({required this.index});

  static const items = [
    _NavItem(Icons.home_outlined, Icons.home_rounded, 'Inicio', '/', SentioColors.primaryLight),
    _NavItem(Icons.edit_note_outlined, Icons.edit_note_rounded, 'Diario', '/journal', Color(0xFF6DB3C4)),
    _NavItem(Icons.spa_outlined, Icons.spa_rounded, 'Herramientas', '/tools', Color(0xFF7B9E87)),
    _NavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Yo', '/profile', Color(0xFFC9A96E)),
  ];

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          height: 74,
          decoration: BoxDecoration(
            color: SentioColors.surface.withValues(alpha: .72),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: SentioColors.border),
          ),
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(child: _NavDot(item: items[i], active: i == index, onTap: () => context.go(items[i].path))),
          ]),
        ),
      ),
    );
  }
}

class _NavDot extends StatelessWidget {
  final _NavItem item;
  final bool active;
  final VoidCallback onTap;
  const _NavDot({required this.item, required this.active, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = active ? item.color : SentioColors.textSecondary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(width: active ? 16 : 0, height: 2, margin: const EdgeInsets.only(bottom: 4), decoration: BoxDecoration(color: item.color, borderRadius: BorderRadius.circular(1))),
        Icon(active ? item.activeIcon : item.icon, color: c, size: 23),
        const SizedBox(height: 3),
        Text(item.label, style: GoogleFonts.manrope(fontSize: 10, fontWeight: active ? FontWeight.w800 : FontWeight.w500, color: c)),
      ]),
    );
  }
}

class _CrisisButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CrisisButton({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: SentioColors.error.withValues(alpha: .16),
          border: Border.all(color: SentioColors.error.withValues(alpha: .5)),
        ),
        child: const Icon(Icons.favorite_rounded, color: SentioColors.error, size: 24),
      ),
    );
  }
}

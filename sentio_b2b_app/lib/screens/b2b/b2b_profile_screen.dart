import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/providers/app_provider.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// «Yo»: datos de la persona, accesos y cierre de sesión.
class B2BProfileScreen extends StatelessWidget {
  const B2BProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final b2b = context.watch<B2BService>();
    final name = app.profile?.fullName ?? app.userName;
    return Scaffold(
      backgroundColor: SentioColors.background,
      body: B2BBody(children: [
        const SizedBox(height: 36),
        Row(children: [
          Container(width: 64, height: 64, alignment: Alignment.center, decoration: BoxDecoration(color: SentioColors.primary.withValues(alpha: .16), borderRadius: BorderRadius.circular(22)),
            child: txt(name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '·', size: 26, w: FontWeight.w800, c: SentioColors.primaryLight)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            txt(name, size: 20, w: FontWeight.w800),
            txt(b2b.companyName, size: 13.5, c: SentioColors.textSecondary),
          ])),
        ]),
        const SizedBox(height: 22),
        B2BTile(icon: Icons.shield_outlined, title: 'Mis permisos', subtitle: 'Promedios, reloj y contacto del psicólogo', onTap: () => context.push('/permisos'), color: SentioColors.primaryLight),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.watch_outlined, title: 'Mi reloj', subtitle: 'Apple Health o Health Connect · sueño a mano', onTap: () => context.push('/reloj'), color: const Color(0xFF6DB3C4)),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.calendar_month_outlined, title: 'Turnos con el psicólogo', onTap: () => context.push('/turnos'), color: const Color(0xFF7B9E87)),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.visibility_outlined, title: 'Qué ve mi empresa', onTap: () => context.push('/empresa'), color: const Color(0xFFC9A96E)),
        const SizedBox(height: 18),
        txt('Herramientas', size: 13, w: FontWeight.w700, c: SentioColors.textSecondary),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.spa_outlined, title: 'Respiración y herramientas', subtitle: 'Ejercicios guiados para calmar el cuerpo', onTap: () => context.push('/tools'), color: const Color(0xFF7B9E87)),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.assignment_outlined, title: 'Test de agotamiento', subtitle: 'Corto y privado', onTap: () => context.push('/tools/burnout'), color: const Color(0xFFD4856A)),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.edit_note_outlined, title: 'Mi diario', subtitle: 'Solo vos lo leés', onTap: () => context.push('/journal'), color: const Color(0xFF6DB3C4)),
        const SizedBox(height: 18),
        txt('Cuenta', size: 13, w: FontWeight.w700, c: SentioColors.textSecondary),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.notifications_outlined, title: 'Recordatorios', onTap: () => context.push('/settings/notifications'), color: SentioColors.textSecondary),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.description_outlined, title: 'Términos y privacidad', onTap: () => context.push('/legal/privacy'), color: SentioColors.textSecondary),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.help_outline_rounded, title: 'Soporte', onTap: () => context.push('/contact'), color: SentioColors.textSecondary),
        const SizedBox(height: 8),
        B2BTile(icon: Icons.logout_rounded, title: 'Cerrar sesión', onTap: () async { await context.read<AppProvider>().signOut(); if (context.mounted) context.go('/auth'); }, color: SentioColors.error),
      ]),
    );
  }
}

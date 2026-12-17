import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/providers/app_provider.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// Inicio del programa de empresas: check-in de hoy, mi estado y accesos.
class B2BHomeScreen extends StatefulWidget {
  const B2BHomeScreen({super.key});
  @override
  State<B2BHomeScreen> createState() => _B2BHomeScreenState();
}

class _B2BHomeScreenState extends State<B2BHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<B2BService>().refreshAll());
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final b2b = context.watch<B2BService>();
    final status = b2b.status ?? const {};
    final todayDone = status['today_checkin'] == true || app.todayCheckin != null;
    final latest = (status['latest_score'] as Map<String, dynamic>?);
    final state = latest?['state'] as String?;
    final streak = app.profile?.checkinStreak ?? 0;

    return Scaffold(
      backgroundColor: SentioColors.background,
      body: B2BBody(children: [
        const SizedBox(height: 36),
        txt('Hola, ${app.userName}', size: 26, w: FontWeight.w800),
        const SizedBox(height: 2),
        txt(b2b.companyName, size: 14, c: SentioColors.textSecondary),
        if (b2b.areaName != null || b2b.shiftName != null)
          txt([b2b.areaName, b2b.shiftName].whereType<String>().join(' · '), size: 13, c: SentioColors.textTertiary),
        const SizedBox(height: 22),

        // Check-in de hoy
        B2BSection(
          accent: todayDone ? SentioColors.border : SentioColors.primaryLight,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(todayDone ? Icons.check_circle_rounded : Icons.favorite_rounded, color: todayDone ? const Color(0xFF2FA36B) : SentioColors.primaryLight, size: 26),
              const SizedBox(width: 10),
              txt(todayDone ? 'Ya registraste cómo estás hoy' : '¿Cómo estás hoy?', size: 18, w: FontWeight.w800),
            ]),
            const SizedBox(height: 6),
            txt(todayDone ? 'Mañana te esperamos de nuevo. Mientras tanto, mirá tu estado o usá una herramienta.' : 'Un minuto: emoción, energía y estrés. Es lo que alimenta tu estado y los promedios del equipo.', size: 13.5, c: SentioColors.textSecondary),
            const SizedBox(height: 14),
            if (!todayDone) B2BButton(label: 'Hacer mi check-in', icon: Icons.edit_note_rounded, onTap: () async { await context.push('/checkin'); if (context.mounted) context.read<B2BService>().refreshAll(); }),
          ]),
        ),
        const SizedBox(height: 14),

        // Mi estado
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            txt('Mi estado', size: 18, w: FontWeight.w800),
            const Spacer(),
            if (streak > 0) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: const Color(0xFFE2A92C).withValues(alpha: .16), borderRadius: BorderRadius.circular(999)), child: txt('$streak días seguidos', size: 12, w: FontWeight.w700, c: const Color(0xFFE2A92C))),
          ]),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            txt(latest?['score']?.toString() ?? '—', size: 44, w: FontWeight.w800, c: stateColor(state), h: 1.0),
            const SizedBox(width: 10),
            Padding(padding: const EdgeInsets.only(bottom: 8), child: txt(stateLabel(state), size: 15, w: FontWeight.w700, c: stateColor(state))),
          ]),
          const SizedBox(height: 6),
          txt('Se calcula con tu check-in y, si lo conectaste, con tu reloj. Solo vos lo ves.', size: 12.5, c: SentioColors.textTertiary),
          const SizedBox(height: 10),
          TrendBars(trend: ((status['trend'] as List?) ?? const []).cast<Map<String, dynamic>>()),
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerRight, child: GestureDetector(onTap: () => context.push('/mi-estado'), child: txt('Ver mi tendencia', size: 13, w: FontWeight.w700, c: SentioColors.primaryLight))),
        ])),
        const SizedBox(height: 14),

        // Accesos
        Row(children: [
          Expanded(child: _Quick(icon: Icons.watch_outlined, label: 'Mi reloj', onTap: () => context.push('/reloj'))),
          const SizedBox(width: 10),
          Expanded(child: _Quick(icon: Icons.calendar_month_outlined, label: 'Turnos', onTap: () => context.push('/turnos'))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _Quick(icon: Icons.shield_outlined, label: 'Permisos', onTap: () => context.push('/permisos'))),
          const SizedBox(width: 10),
          Expanded(child: _Quick(icon: Icons.visibility_outlined, label: 'Qué ve mi empresa', onTap: () => context.push('/empresa'))),
        ]),
      ]),
    );
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Quick({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: SentioColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: SentioColors.border)),
        child: Row(children: [
          Icon(icon, color: SentioColors.primaryLight, size: 20),
          const SizedBox(width: 10),
          Expanded(child: txt(label, size: 13.5, w: FontWeight.w700)),
        ]),
      ),
    );
  }
}

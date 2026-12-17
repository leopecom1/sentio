import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// Mi tendencia y cómo se calcula el estado (regla a la vista, sin cajas negras).
class B2BStatusScreen extends StatelessWidget {
  const B2BStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.watch<B2BService>().status ?? const {};
    final latest = (status['latest_score'] as Map<String, dynamic>?);
    final comps = (latest?['components'] as Map<String, dynamic>?) ?? const {};
    final trend = ((status['trend'] as List?) ?? const []).cast<Map<String, dynamic>>();
    return B2BPage(
      title: 'Mi estado',
      subtitle: null,
      child: B2BBody(children: [
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          txt('Últimos ${trend.length} días con check-in', size: 13, w: FontWeight.w700, c: SentioColors.textSecondary),
          const SizedBox(height: 10),
          TrendBars(trend: trend),
        ])),
        const SizedBox(height: 14),
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          txt('Cómo se calcula', size: 16, w: FontWeight.w800),
          const SizedBox(height: 8),
          txt('Sale de tu último check-in del día. Arranca en 50 y suma o resta:', size: 13.5, c: SentioColors.textSecondary),
          const SizedBox(height: 8),
          const _Rule('Energía alta suma hasta +16 · energía baja resta hasta −16.'),
          const _Rule('Estrés alto resta hasta −20 · estrés bajo suma hasta +20.'),
          const _Rule('Claridad y motivación: hasta ±4 cada una.'),
          const _Rule('Con el reloj conectado: dormir menos de 7 h resta 3, menos de 6 h resta 6; la variabilidad del ritmo cardíaco baja resta 4.'),
          const SizedBox(height: 10),
          txt('67 o más: buen estado · 45 a 66: regular · menos de 45: en alerta.', size: 13.5, w: FontWeight.w700),
          if (comps.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in comps.entries)
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: SentioColors.background, borderRadius: BorderRadius.circular(999), border: Border.all(color: SentioColors.divider)),
                  child: txt('${_name(e.key)} ${(e.value as num) >= 0 ? '+' : ''}${e.value}', size: 12, c: SentioColors.textSecondary)),
            ]),
          ],
        ])),
        const SizedBox(height: 14),
        B2BSection(accent: const Color(0xFF2FA36B).withValues(alpha: .5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.lock_rounded, color: Color(0xFF2FA36B), size: 20),
          const SizedBox(width: 12, height: 20),
          Expanded(child: txt('Este número es tuyo. Tu empresa solo recibe promedios de grupos de 5 o más personas, nunca tu puntaje.', size: 13.5, c: SentioColors.textSecondary)),
        ])),
      ]),
    );
  }

  String _name(String k) => switch (k) {
    'base' => 'Base', 'energy' => 'Energía', 'stress' => 'Estrés', 'clarity' => 'Claridad', 'motivation' => 'Motivación',
    'sleep' => 'Sueño', 'hrv' => 'Variabilidad', 'resting_hr' => 'Ritmo en reposo', _ => k,
  };
}

class _Rule extends StatelessWidget {
  final String text;
  const _Rule(this.text);
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('•', style: TextStyle(color: SentioColors.primaryLight, height: 1.35)),
    const SizedBox(width: 8),
    Expanded(child: txt(text, size: 13.5, c: SentioColors.textSecondary)),
  ]));
}

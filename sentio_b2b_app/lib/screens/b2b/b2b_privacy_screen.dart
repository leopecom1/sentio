import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// «Lo que tu empresa ve y lo que no», en una pantalla. Y la salida del programa.
class B2BPrivacyScreen extends StatelessWidget {
  const B2BPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final b2b = context.watch<B2BService>();
    final info = b2b.companyInfo;
    final where = [if (b2b.areaName != null) 'Área: ${b2b.areaName}', if (b2b.shiftName != null) 'Turno: ${b2b.shiftName}'].join(' · ');
    return B2BPage(
      title: 'Qué ve mi empresa',
      child: B2BBody(children: [
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: SentioColors.primary.withValues(alpha: .16), borderRadius: BorderRadius.circular(14)), child: Center(child: txt(b2b.companyName.substring(0, 1).toUpperCase(), size: 20, w: FontWeight.w800, c: SentioColors.primaryLight))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              txt(b2b.companyName, size: 16, w: FontWeight.w800),
              txt(where.isEmpty ? 'Tu empresa' : where, size: 12.5, c: SentioColors.textSecondary),
            ])),
          ]),
          if (info['dpa_signed'] == true) ...[const SizedBox(height: 10), txt('Acuerdo de tratamiento de datos firmado por la empresa.', size: 12, c: SentioColors.textTertiary)],
        ])),
        const SizedBox(height: 14),
        B2BSection(accent: const Color(0xFF2FA36B).withValues(alpha: .5), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.visibility_rounded, color: Color(0xFF2FA36B), size: 20), const SizedBox(width: 10), txt('Lo que ve', size: 16, w: FontWeight.w800)]),
          const SizedBox(height: 8),
          const _Line('Promedios de estado por área o turno, siempre de grupos de 5 o más personas.'),
          const _Line('Cuánta gente hizo el check-in y cuántos conectó el reloj (porcentajes).'),
          const _Line('Cuántas sesiones con el psicólogo se usaron del cupo del mes.'),
          const _Line('Alertas de grupo («turno noche está en zona de alerta») con una acción sugerida.'),
        ])),
        const SizedBox(height: 14),
        B2BSection(accent: SentioColors.error.withValues(alpha: .5), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Icon(Icons.visibility_off_rounded, color: SentioColors.error, size: 20), const SizedBox(width: 10), txt('Lo que nunca ve', size: 16, w: FontWeight.w800)]),
          const SizedBox(height: 8),
          const _Line('Tus check-ins, tu puntaje, tu tendencia.'),
          const _Line('Tu sueño, tu ritmo cardíaco ni ningún dato del reloj.'),
          const _Line('Lo que escribís en tu diario o lo que hablás con el psicólogo.'),
          const _Line('Si pediste turno, cuándo ni por qué.'),
        ])),
        const SizedBox(height: 14),
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          txt('Cómo se garantiza', size: 16, w: FontWeight.w800),
          const SizedBox(height: 8),
          const _Line('Los datos de salud viven en tablas separadas, con reglas en la base de datos: Recursos Humanos no tiene acceso, ni siquiera desde el panel.'),
          const _Line('Los grupos de menos de 5 personas se ocultan o se juntan en «Otros».'),
          const _Line('Todo lo que consulta RR. HH. queda anotado en una auditoría.'),
          const SizedBox(height: 6),
          GestureDetector(onTap: () => context.push('/permisos'), child: txt('Revisar mis permisos', size: 13, w: FontWeight.w700, c: SentioColors.primaryLight)),
        ])),
        const SizedBox(height: 18),
        B2BButton(label: 'Salir del programa', secondary: true, onTap: () => _confirmLeave(context)),
        const SizedBox(height: 8),
        txt('Al salir se borran tus datos del programa (puntajes, reloj y permisos). Tus check-ins y tu diario quedan, porque son tuyos.', size: 12.5, c: SentioColors.textTertiary),
      ]),
    );
  }

  Future<void> _confirmLeave(BuildContext context) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: SentioColors.surface,
      title: txt('¿Salir del programa?', size: 18, w: FontWeight.w800),
      content: txt('Vas a dejar de aparecer en los promedios de tu empresa y se borran tus datos del programa. Podés volver a unirte con el código.', size: 14, c: SentioColors.textSecondary),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: txt('Cancelar', size: 14, c: SentioColors.textSecondary)),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salir', style: TextStyle(color: SentioColors.error, fontWeight: FontWeight.w700))),
      ],
    ));
    if (ok != true || !context.mounted) return;
    try {
      await context.read<B2BService>().leave();
      if (context.mounted) context.go('/join');
    } catch (_) {
      if (context.mounted) snack(context, 'No se pudo salir del programa. Probá de nuevo.');
    }
  }
}

class _Line extends StatelessWidget {
  final String text;
  const _Line(this.text);
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('•', style: TextStyle(color: SentioColors.textSecondary, height: 1.35)),
    const SizedBox(width: 8),
    Expanded(child: txt(text, size: 13.5, c: SentioColors.textSecondary)),
  ]));
}

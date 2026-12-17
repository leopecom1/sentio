import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// Permisos, uno por uno. Cambiar uno tarda un segundo y queda asentado.
class B2BConsentsScreen extends StatelessWidget {
  const B2BConsentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final b2b = context.watch<B2BService>();
    Future<void> set(String type, bool v) async {
      try {
        await context.read<B2BService>().setConsent(type, v);
        if (context.mounted) snack(context, v ? 'Permiso activado' : 'Permiso quitado');
      } catch (_) {
        if (context.mounted) snack(context, 'No se pudo guardar. Probá de nuevo.');
      }
    }

    return B2BPage(
      title: 'Mis permisos',
      child: B2BBody(children: [
        txt('Vos decidís. Cada permiso se puede activar o quitar cuando quieras, y cambiarlo no te saca del programa.', size: 13.5, c: SentioColors.textSecondary),
        const SizedBox(height: 16),
        B2BSection(child: Column(children: [
          _Row(
            icon: Icons.groups_2_outlined,
            title: 'Promedios de equipo',
            subtitle: 'Tus respuestas se suman a los promedios de tu área o turno. Solo se muestran grupos de 5 o más; tu nombre y tu puntaje nunca aparecen.',
            value: b2b.consentGranted('aggregates'),
            onChanged: (v) => set('aggregates', v),
          ),
        ])),
        const SizedBox(height: 12),
        B2BSection(child: Column(children: [
          _Row(
            icon: Icons.watch_outlined,
            title: 'Reloj o pulsera',
            subtitle: 'Permite leer sueño, variabilidad del ritmo cardíaco y ritmo en reposo desde Apple Health o Health Connect para ajustar tu estado. En detalle, solo lo ves vos.',
            value: b2b.consentGranted('wearable'),
            onChanged: (v) => set('wearable', v),
          ),
        ])),
        const SizedBox(height: 12),
        B2BSection(child: Column(children: [
          _Row(
            icon: Icons.support_agent_outlined,
            title: 'Contacto del psicólogo',
            subtitle: 'Permite que el psicólogo del programa vea tu nombre y te contacte si pedís turno. Lo que se habla en sesión nunca llega a la empresa.',
            value: b2b.consentGranted('care_contact'),
            onChanged: (v) => set('care_contact', v),
          ),
        ])),
        const SizedBox(height: 18),
        txt('Cada cambio queda anotado con fecha y hora, para que siempre puedas demostrar qué autorizaste.', size: 12.5, c: SentioColors.textTertiary),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _Row({required this.icon, required this.title, required this.subtitle, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 40, height: 40, decoration: BoxDecoration(color: SentioColors.primaryLight.withValues(alpha: .16), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: SentioColors.primaryLight, size: 22)),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        txt(title, size: 15.5, w: FontWeight.w800),
        const SizedBox(height: 4),
        txt(subtitle, size: 13, c: SentioColors.textSecondary),
      ])),
      const SizedBox(width: 10),
      Switch(value: value, activeTrackColor: SentioColors.primaryLight, onChanged: onChanged),
    ]);
  }
}

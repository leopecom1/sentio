import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// Turnos con el psicólogo del programa. La empresa solo sabe que hubo sesión, nunca el contenido.
class B2BAppointmentsScreen extends StatefulWidget {
  const B2BAppointmentsScreen({super.key});
  @override
  State<B2BAppointmentsScreen> createState() => _B2BAppointmentsScreenState();
}

class _B2BAppointmentsScreenState extends State<B2BAppointmentsScreen> {
  final _slots = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<B2BService>().loadAppointments());
  }

  Future<void> _request() async {
    final text = _slots.text.trim();
    if (text.length < 5) { snack(context, 'Contanos qué días y horarios te vienen bien'); return; }
    setState(() => _sending = true);
    try {
      final b2b = context.read<B2BService>();
      if (!b2b.consentGranted('care_contact')) await b2b.setConsent('care_contact', true);
      await b2b.requestAppointment(text);
      _slots.clear();
      if (mounted) snack(context, 'Pedido enviado. El psicólogo te va a contactar.');
    } catch (_) {
      if (mounted) snack(context, 'No se pudo enviar. Probá de nuevo.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = context.watch<B2BService>().appointments;
    return B2BPage(
      title: 'Turnos con el psicólogo',
      child: B2BBody(children: [
        txt('Sesiones por videollamada con el psicólogo del programa. Pedí turno cuando lo necesites: no hace falta que sea una crisis.', size: 13.5, c: SentioColors.textSecondary),
        const SizedBox(height: 16),
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          txt('Pedir un turno', size: 16, w: FontWeight.w800),
          const SizedBox(height: 10),
          B2BField(label: '¿Qué días y horarios te vienen bien?', hint: 'Ej. martes o jueves a partir de las 17', controller: _slots, maxLines: 3, capitalization: TextCapitalization.sentences),
          const SizedBox(height: 8),
          txt('Para poder contactarte se activa el permiso «Contacto del psicólogo». Tu empresa no ve nada de esto.', size: 12, c: SentioColors.textTertiary),
          const SizedBox(height: 12),
          B2BButton(label: 'Enviar pedido', icon: Icons.send_rounded, loading: _sending, onTap: _request),
        ])),
        const SizedBox(height: 18),
        txt('Mis turnos', size: 13, w: FontWeight.w700, c: SentioColors.textSecondary),
        const SizedBox(height: 8),
        if (list.isEmpty)
          B2BSection(child: txt('Todavía no pediste ningún turno.', size: 13.5, c: SentioColors.textTertiary))
        else
          for (final a in list)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: B2BTile(
              icon: a['state'] == 'done' ? Icons.check_circle_outline_rounded : Icons.calendar_today_outlined,
              title: a['scheduled_at'] == null ? 'Pedido: ${a['requested_slots']}' : prettyDateTime(a['scheduled_at']),
              subtitle: appointmentLabel(a['state'] as String?) + (a['state'] == 'done' ? ' · la empresa solo sabe que hubo sesión' : ''),
              onTap: (a['state'] == 'requested' || a['state'] == 'scheduled') ? () => _cancel(a['id'] as String) : null,
            )),
        if (list.any((a) => a['state'] == 'requested' || a['state'] == 'scheduled'))
          txt('Tocá un turno para cancelarlo.', size: 12, c: SentioColors.textTertiary),
      ]),
    );
  }

  Future<void> _cancel(String id) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: SentioColors.surface,
      title: txt('¿Cancelar este turno?', size: 17, w: FontWeight.w800),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: txt('No', size: 14, c: SentioColors.textSecondary)),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sí, cancelar', style: TextStyle(color: SentioColors.error, fontWeight: FontWeight.w700))),
      ],
    ));
    if (ok != true || !mounted) return;
    try { await context.read<B2BService>().cancelAppointment(id); } catch (_) { if (mounted) snack(context, 'No se pudo cancelar.'); }
  }
}

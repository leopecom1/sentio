import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/providers/app_provider.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// Unirse a la empresa: nombre, código de invitación y permisos elegidos uno por uno.
class B2BJoinScreen extends StatefulWidget {
  const B2BJoinScreen({super.key});
  @override
  State<B2BJoinScreen> createState() => _B2BJoinScreenState();
}

class _B2BJoinScreenState extends State<B2BJoinScreen> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  bool _aggregates = true;
  bool _wearable = false;
  bool _care = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name.text = context.read<AppProvider>().profile?.fullName ?? '';
  }

  Future<void> _join() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) { snack(context, 'Ingresá el código que te pasó tu empresa'); return; }
    setState(() => _saving = true);
    try {
      await context.read<B2BService>().join(code: code, name: _name.text.trim(), consents: {
        'aggregates': _aggregates, 'wearable': _wearable, 'care_contact': _care,
      });
      await context.read<AppProvider>().refreshProfile();
      if (mounted) context.go('/');
    } catch (e) {
      if (mounted) snack(context, _friendly(e.toString()));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _friendly(String e) {
    if (e.contains('código no corresponde')) return 'El código no corresponde a ninguna empresa. Revisalo con RR. HH.';
    if (e.contains('pausado')) return 'El programa de esta empresa está pausado por ahora.';
    return 'No pudimos unirte. Probá de nuevo en un momento.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SentioColors.background,
      body: B2BBody(children: [
        const SizedBox(height: 40),
        txt('Unite al programa de tu empresa', size: 26, w: FontWeight.w800),
        const SizedBox(height: 8),
        txt('Te dieron un código de 8 letras y números. Con él quedás dentro del programa.', size: 15, c: SentioColors.textSecondary),
        const SizedBox(height: 26),
        B2BField(label: 'Tu nombre', hint: 'Cómo te llaman en el trabajo', controller: _name, capitalization: TextCapitalization.words),
        const SizedBox(height: 16),
        B2BField(label: 'Código de invitación', hint: 'Ej. A1B2C3D4', controller: _code, capitalization: TextCapitalization.characters),
        const SizedBox(height: 26),
        txt('Tus permisos', size: 13, w: FontWeight.w700, c: SentioColors.textSecondary),
        const SizedBox(height: 8),
        txt('Los podés cambiar cuando quieras. Nada es obligatorio para usar la app.', size: 13, c: SentioColors.textTertiary),
        const SizedBox(height: 12),
        B2BSection(child: Column(children: [
          _ConsentRow(
            title: 'Promedios de equipo', subtitle: 'Tus respuestas se suman a promedios de grupos de 5 o más. Nunca se muestra tu nombre ni tu puntaje.',
            value: _aggregates, onChanged: (v) => setState(() => _aggregates = v),
          ),
          const Divider(color: SentioColors.divider, height: 28),
          _ConsentRow(
            title: 'Reloj o pulsera', subtitle: 'Sueño y ritmo cardíaco de Apple Health o Health Connect. Solo vos los ves en detalle.',
            value: _wearable, onChanged: (v) => setState(() => _wearable = v),
          ),
          const Divider(color: SentioColors.divider, height: 28),
          _ConsentRow(
            title: 'Contacto del psicólogo', subtitle: 'Permite que el psicólogo del programa te contacte si pedís turno. La empresa no ve esto.',
            value: _care, onChanged: (v) => setState(() => _care = v),
          ),
        ])),
        const SizedBox(height: 26),
        B2BButton(label: 'Unirme', loading: _saving, onTap: _join),
      ]),
    );
  }
}

class _ConsentRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _ConsentRow({required this.title, required this.subtitle, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        txt(title, size: 15, w: FontWeight.w700),
        const SizedBox(height: 4),
        txt(subtitle, size: 13, c: SentioColors.textSecondary),
      ])),
      const SizedBox(width: 12),
      Switch(value: value, activeTrackColor: SentioColors.primaryLight, onChanged: onChanged),
    ]);
  }
}

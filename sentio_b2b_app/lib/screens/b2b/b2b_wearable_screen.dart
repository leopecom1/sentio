import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/services/wearable_service.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// Conexión del reloj o pulsera (Apple Health / Health Connect) y registro manual de sueño.
class B2BWearableScreen extends StatefulWidget {
  const B2BWearableScreen({super.key});
  @override
  State<B2BWearableScreen> createState() => _B2BWearableScreenState();
}

class _B2BWearableScreenState extends State<B2BWearableScreen> {
  bool _busy = false;
  String? _message;
  int _manualHours = 7;
  int _manualMinutes = 30;

  Future<void> _connect() async {
    final b2b = context.read<B2BService>();
    setState(() { _busy = true; _message = null; });
    try {
      if (!b2b.consentGranted('wearable')) {
        await b2b.setConsent('wearable', true);
      }
      final ok = await WearableService.instance.connect();
      if (!ok) {
        setState(() => _message = 'No se dieron todos los permisos. Podés volver a intentar cuando quieras.');
        return;
      }
      final days = await WearableService.instance.readLastDays(7);
      for (final d in days) {
        await b2b.upsertWearable(day: d.day, sleepMinutes: d.sleepMinutes, hrvMs: d.hrvMs, restingHr: d.restingHr, steps: d.steps,
          source: defaultTargetPlatform == TargetPlatform.iOS ? 'apple_health' : 'health_connect');
      }
      setState(() => _message = days.isEmpty ? 'Conectado. Todavía no encontramos sueño ni ritmo cardíaco de los últimos 7 días.' : 'Conectado. Se cargaron ${days.length} días de datos.');
      await b2b.loadStatus();
    } catch (e) {
      setState(() => _message = 'No pudimos leer ${WearableService.instance.platformName}. ¿Está instalado y con datos?');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveManual() async {
    final b2b = context.read<B2BService>();
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
    setState(() => _busy = true);
    try {
      await b2b.upsertWearable(day: yesterday, sleepMinutes: _manualHours * 60 + _manualMinutes);
      setState(() => _message = 'Guardado: anoche dormiste ${_manualHours} h ${_manualMinutes.toString().padLeft(2, '0')}.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b2b = context.watch<B2BService>();
    final week = b2b.wearableWeek;
    return B2BPage(
      title: 'Mi reloj',
      child: B2BBody(children: [
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.watch_outlined, color: SentioColors.primaryLight, size: 26),
            const SizedBox(width: 12),
            txt('Conectar ${WearableService.instance.platformName}', size: 17, w: FontWeight.w800),
          ]),
          const SizedBox(height: 8),
          txt('Leemos solo sueño, variabilidad del ritmo cardíaco, ritmo en reposo y pasos de los últimos 7 días. Cada día queda resumido en una fila. El detalle por minuto nunca sale del teléfono.', size: 13.5, c: SentioColors.textSecondary),
          const SizedBox(height: 8),
          txt('Al conectar se activa el permiso «Reloj o pulsera».', size: 12.5, c: SentioColors.textTertiary),
          const SizedBox(height: 14),
          B2BButton(label: _busy ? 'Leyendo…' : 'Conectar y sincronizar', icon: Icons.sync_rounded, loading: _busy, onTap: _connect),
          if (_message != null) ...[const SizedBox(height: 10), txt(_message!, size: 13, w: FontWeight.w600, c: SentioColors.primaryLight)],
        ])),
        const SizedBox(height: 14),
        txt('Últimos días', size: 13, w: FontWeight.w700, c: SentioColors.textSecondary),
        const SizedBox(height: 8),
        B2BSection(child: week.isEmpty
            ? txt('Sin datos todavía. Conectá tu reloj o anotá tu sueño a mano.', size: 13.5, c: SentioColors.textTertiary)
            : Column(children: [
                for (final d in week)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
                    SizedBox(width: 46, child: txt(prettyDate(DateTime.parse(d['day'] as String)), size: 13, w: FontWeight.w700)),
                    Icon(Icons.bedtime_outlined, size: 16, color: SentioColors.textSecondary),
                    const SizedBox(width: 4),
                    SizedBox(width: 74, child: txt(_fmtMin(d['sleep_minutes'] as int?), size: 13)),
                    Icon(Icons.monitor_heart_outlined, size: 16, color: SentioColors.textSecondary),
                    const SizedBox(width: 4),
                    SizedBox(width: 40, child: txt(d['hrv_ms'] == null ? '—' : '${d['hrv_ms']} ms', size: 13)),
                    Icon(Icons.favorite_outline, size: 15, color: SentioColors.textSecondary),
                    const SizedBox(width: 4),
                    txt(d['resting_hr'] == null ? '—' : '${d['resting_hr']} lpm', size: 13),
                    const Spacer(),
                    if (d['source'] == 'manual') txt('a mano', size: 11, c: SentioColors.textTertiary),
                  ])),
              ])),
        const SizedBox(height: 14),
        B2BSection(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          txt('Anotar mi sueño de anoche', size: 16, w: FontWeight.w800),
          const SizedBox(height: 4),
          txt('Si no usás reloj, podés cargarlo a mano. Solo se guarda el total de horas.', size: 13, c: SentioColors.textSecondary),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Stepper(label: '${_manualHours} h', onMinus: () => setState(() => _manualHours = (_manualHours - 1).clamp(0, 16)), onPlus: () => setState(() => _manualHours = (_manualHours + 1).clamp(0, 16))),
            const SizedBox(width: 14),
            _Stepper(label: '${_manualMinutes.toString().padLeft(2, '0')} min', onMinus: () => setState(() => _manualMinutes = (_manualMinutes - 15) % 60), onPlus: () => setState(() => _manualMinutes = (_manualMinutes + 15) % 60)),
          ]),
          const SizedBox(height: 12),
          B2BButton(label: 'Guardar', secondary: true, onTap: _busy ? null : _saveManual),
        ])),
      ]),
    );
  }

  String _fmtMin(int? m) => m == null ? '—' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
}

class _Stepper extends StatelessWidget {
  final String label;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  const _Stepper({required this.label, required this.onMinus, required this.onPlus});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(color: SentioColors.background, borderRadius: BorderRadius.circular(12), border: Border.all(color: SentioColors.divider)),
      child: Row(children: [
        _Btn(icon: Icons.remove, onTap: onMinus),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: txt(label, size: 15, w: FontWeight.w700)),
        _Btn(icon: Icons.add, onTap: onPlus),
      ]),
    );
  }
}

class _Btn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _Btn({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) => IconButton(visualDensity: VisualDensity.compact, icon: Icon(icon, size: 18, color: SentioColors.primaryLight), onPressed: onTap);
}

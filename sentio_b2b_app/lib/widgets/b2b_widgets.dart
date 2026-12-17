import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:sentio_b2b_app/config/theme.dart';

/// Piezas comunes de las pantallas del programa de empresas.
Text txt(String s, {double size = 15, FontWeight w = FontWeight.w500, Color? c, double h = 1.35}) =>
    Text(s, style: GoogleFonts.manrope(fontSize: size, fontWeight: w, color: c ?? SentioColors.textPrimary, height: h));

class B2BPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget>? actions;
  const B2BPage({super.key, required this.title, this.subtitle, required this.child, this.actions});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SentioColors.background,
      appBar: AppBar(
        backgroundColor: SentioColors.background,
        foregroundColor: SentioColors.textPrimary,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new, size: 20), onPressed: () => context.canPop() ? context.pop() : context.go('/')),
        actions: actions,
        title: txt(title, size: 18, w: FontWeight.w700),
      ),
      body: child,
    );
  }
}

class B2BBody extends StatelessWidget {
  final List<Widget> children;
  const B2BBody({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 110), children: children),
    );
  }
}

class B2BSection extends StatelessWidget {
  final Widget child;
  final Color? accent;
  const B2BSection({super.key, required this.child, this.accent});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: SentioColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent ?? SentioColors.border, width: accent == null ? 1 : 1.2),
      ),
      child: child,
    );
  }
}

class B2BTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? color;
  const B2BTile({super.key, required this.icon, required this.title, this.subtitle, this.onTap, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? SentioColors.primaryLight;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: SentioColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: SentioColors.border),
          ),
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: c.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: c, size: 22)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              txt(title, size: 15, w: FontWeight.w700),
              if (subtitle != null) ...[const SizedBox(height: 2), txt(subtitle!, size: 12.5, c: SentioColors.textSecondary)],
            ])),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: SentioColors.textSecondary, size: 20),
          ]),
        ),
      ),
    );
  }
}

class B2BButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final IconData? icon;
  final bool secondary;
  const B2BButton({super.key, required this.label, this.onTap, this.loading = false, this.icon, this.secondary = false});
  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    return Opacity(
      opacity: enabled ? 1 : .55,
      child: Material(
        color: secondary ? Colors.transparent : SentioColors.primary,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: Container(
            height: 52,
            alignment: Alignment.center,
            decoration: secondary ? BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: SentioColors.primaryLight)) : null,
            child: loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[Icon(icon, size: 18, color: secondary ? SentioColors.primaryLight : Colors.white), const SizedBox(width: 8)],
                    txt(label, size: 15, w: FontWeight.w700, c: secondary ? SentioColors.primaryLight : Colors.white),
                  ]),
          ),
        ),
      ),
    );
  }
}

class B2BField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final int maxLines;
  final TextInputType? keyboard;
  final TextCapitalization capitalization;
  const B2BField({super.key, required this.label, required this.controller, this.hint, this.maxLines = 1, this.keyboard, this.capitalization = TextCapitalization.none});
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      txt(label, size: 13, w: FontWeight.w700, c: SentioColors.textSecondary),
      const SizedBox(height: 8),
      TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboard,
        textCapitalization: capitalization,
        style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w600, color: SentioColors.textPrimary),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.manrope(fontSize: 15, color: SentioColors.textTertiary),
          filled: true,
          fillColor: SentioColors.background,
          counterText: '',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: SentioColors.divider)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: SentioColors.divider)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: SentioColors.primaryLight)),
        ),
      ),
    ]);
  }
}

/// Estado de una persona o grupo a partir del puntaje 0-100 (misma regla que la base).
String stateLabel(String? state) => switch (state) { 'good' => 'Buen estado', 'fair' => 'Regular', 'alert' => 'En alerta', _ => 'Sin datos' };
Color stateColor(String? state) => switch (state) { 'good' => const Color(0xFF2FA36B), 'fair' => const Color(0xFFE2A92C), 'alert' => const Color(0xFFE0523C), _ => SentioColors.textSecondary };

/// Barras simples de tendencia (últimos días).
class TrendBars extends StatelessWidget {
  final List<Map<String, dynamic>> trend; // [{day, score, state}]
  const TrendBars({super.key, required this.trend});
  @override
  Widget build(BuildContext context) {
    if (trend.isEmpty) return txt('Todavía no hay suficientes días con check-in para dibujar tu tendencia.', size: 13.5, c: SentioColors.textSecondary);
    return SizedBox(
      height: 120,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final e in trend)
          Expanded(child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Container(
                height: 6 + 100 * ((e['score'] as num? ?? 0) / 100),
                decoration: BoxDecoration(color: stateColor(e['state'] as String?), borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(height: 6),
              txt('${(DateTime.parse(e['day'] as String).day)}', size: 10, c: SentioColors.textTertiary),
            ]),
          )),
      ]),
    );
  }
}

void snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: txt(message, size: 14, w: FontWeight.w600, c: Colors.white),
    backgroundColor: const Color(0xFF1A1A1A),
    behavior: SnackBarBehavior.floating,
    margin: const EdgeInsets.fromLTRB(20, 0, 20, 90),
  ));
}

String prettyDate(DateTime d) {
  const m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  return '${d.day} ${m[d.month - 1]}';
}

String prettyDateTime(dynamic v) {
  if (v == null) return '';
  final d = DateTime.tryParse(v.toString())?.toLocal();
  if (d == null) return v.toString();
  const m = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  return '${d.day} ${m[d.month - 1]} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String appointmentLabel(String? s) => switch (s) {
  'requested' => 'Solicitado',
  'scheduled' => 'Confirmado',
  'done' => 'Realizada',
  'cancelled' => 'Cancelado',
  _ => '—',
};

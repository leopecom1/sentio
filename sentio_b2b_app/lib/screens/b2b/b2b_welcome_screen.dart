import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/widgets/b2b_widgets.dart';

/// Primera pantalla (sin sesión): qué es el programa y cómo entrar.
class B2BWelcomeScreen extends StatelessWidget {
  const B2BWelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SentioColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(children: [
            const Spacer(),
            Container(
              width: 84, height: 84,
              decoration: BoxDecoration(color: SentioColors.primary.withValues(alpha: .16), borderRadius: BorderRadius.circular(26)),
              child: const Icon(Icons.groups_2_rounded, color: SentioColors.primaryLight, size: 42),
            ),
            const SizedBox(height: 22),
            txt('B2Better para empresas', size: 28, w: FontWeight.w800),
            const SizedBox(height: 10),
            txt('El programa de bienestar emocional de tu empresa, en tu celular.', size: 16, c: SentioColors.textSecondary),
            const Spacer(),
            const B2BPoint(icon: Icons.favorite_outline_rounded, text: 'Registrá cómo te sentís en menos de un minuto por día.'),
            const B2BPoint(icon: Icons.watch_outlined, text: 'Conectá tu reloj si querés: sueño y ritmo cardíaco ayudan a entender cómo venís.'),
            const B2BPoint(icon: Icons.lock_outline_rounded, text: 'Tu empresa nunca ve tus respuestas ni tu nombre: solo promedios de grupos de 5 o más personas.'),
            const B2BPoint(icon: Icons.support_agent_rounded, text: 'Pedí turno con el psicólogo del programa cuando lo necesites.'),
            const Spacer(),
            B2BButton(label: 'Ya tengo cuenta', onTap: () => context.push('/auth?mode=login')),
            const SizedBox(height: 10),
            B2BButton(label: 'Crear mi cuenta', secondary: true, onTap: () => context.push('/auth?mode=register')),
            const SizedBox(height: 6),
          ]),
        ),
      ),
    );
  }
}

class B2BPoint extends StatelessWidget {
  final IconData icon;
  final String text;
  const B2BPoint({super.key, required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: SentioColors.primaryLight, size: 22),
        const SizedBox(width: 14, height: 22),
        Expanded(child: txt(text, size: 14.5)),
      ]),
    );
  }
}

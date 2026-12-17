import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sentio_b2b_app/providers/app_provider.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/screens/auth/auth_screen.dart';
import 'package:sentio_b2b_app/screens/auth/forgot_password_screen.dart';
import 'package:sentio_b2b_app/screens/auth/pending_approval_screen.dart';
import 'package:sentio_b2b_app/screens/force_update_screen.dart';
import 'package:sentio_b2b_app/screens/checkin/checkin_screen.dart';
import 'package:sentio_b2b_app/screens/journal/journal_screen.dart';
import 'package:sentio_b2b_app/screens/journal/journal_entry_screen.dart';
import 'package:sentio_b2b_app/screens/journal/voice_note_screen.dart';
import 'package:sentio_b2b_app/screens/tools/tools_screen.dart';
import 'package:sentio_b2b_app/screens/tools/tool_detail_screen.dart';
import 'package:sentio_b2b_app/screens/tools/burnout_test_screen.dart';
import 'package:sentio_b2b_app/screens/routines/routine_screen.dart';
import 'package:sentio_b2b_app/screens/crisis/crisis_screen.dart';
import 'package:sentio_b2b_app/screens/support/contact_screen.dart';
import 'package:sentio_b2b_app/screens/settings/notification_settings_screen.dart';
import 'package:sentio_b2b_app/screens/legal/legal_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_welcome_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_join_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_home_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_status_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_consents_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_wearable_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_privacy_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_appointments_screen.dart';
import 'package:sentio_b2b_app/screens/b2b/b2b_profile_screen.dart';
import 'package:sentio_b2b_app/widgets/b2b_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

/// Rutas del programa de empresas. Flujo:
/// sin sesión → bienvenida → entrada/registro → unirse con código → inicio.
GoRouter createRouter(AppProvider appProvider, B2BService b2b) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: Listenable.merge([appProvider, b2b]),
    redirect: (context, state) {
      final path = state.matchedLocation;
      final isAuth = appProvider.isAuthenticated;

      // Páginas siempre accesibles
      if (path == '/legal/terms' || path == '/legal/privacy' || path == '/forgot-password' || path == '/crisis') return null;

      if (appProvider.forceUpdateRequired) return path == '/force-update' ? null : '/force-update';
      if (path == '/force-update') return '/';

      if (!isAuth) {
        if (path == '/auth') return null;
        if (path == '/onboarding') return null;
        return '/onboarding';
      }

      if (appProvider.requireAccountApproval && appProvider.profile != null && !appProvider.isApproved) {
        return path == '/pending-approval' ? null : '/pending-approval';
      }

      if (path == '/onboarding' || path == '/auth' || path == '/pending-approval') return '/';

      // Con sesión pero sin empresa: a unirse con el código. Si todavía no sabemos si pertenece
      // a una (o no hay conexión), no redirigimos para no sacarlo de donde está.
      if (path != '/join' && !b2b.hasCompany) {
        if (!b2b.companyLoaded || b2b.error != null) return null;
        return '/join';
      }
      if (path == '/join' && b2b.hasCompany) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/onboarding', builder: (c, s) => const B2BWelcomeScreen()),
      GoRoute(path: '/auth', builder: (c, s) => const AuthScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/forgot-password', builder: (c, s) => const ForgotPasswordScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/force-update', builder: (c, s) => const ForceUpdateScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/pending-approval', builder: (c, s) => const PendingApprovalScreen(), parentNavigatorKey: _rootNavigatorKey),
      GoRoute(path: '/join', builder: (c, s) => const B2BJoinScreen(), parentNavigatorKey: _rootNavigatorKey),

      GoRoute(path: '/crisis', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const CrisisScreen()),
      GoRoute(path: '/contact', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const ContactScreen()),
      GoRoute(path: '/journal/new', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const JournalEntryScreen()),
      GoRoute(path: '/journal/voice', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const VoiceNoteScreen()),
      GoRoute(path: '/journal/:id', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => JournalEntryScreen(entryId: s.pathParameters['id']!)),
      GoRoute(path: '/checkin', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const CheckinScreen()),
      GoRoute(path: '/tool/:id', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => ToolDetailScreen(toolId: s.pathParameters['id']!)),
      GoRoute(path: '/routine/:id', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => RoutineScreen(routineId: s.pathParameters['id']!)),
      GoRoute(path: '/tools/burnout', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const BurnoutTestScreen()),
      GoRoute(path: '/mi-estado', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const B2BStatusScreen()),
      GoRoute(path: '/permisos', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const B2BConsentsScreen()),
      GoRoute(path: '/reloj', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const B2BWearableScreen()),
      GoRoute(path: '/empresa', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const B2BPrivacyScreen()),
      GoRoute(path: '/turnos', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const B2BAppointmentsScreen()),
      GoRoute(path: '/settings/notifications', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const NotificationSettingsScreen()),
      GoRoute(path: '/legal/terms', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const LegalScreen(type: LegalDocType.terms)),
      GoRoute(path: '/legal/privacy', parentNavigatorKey: _rootNavigatorKey, builder: (c, s) => const LegalScreen(type: LegalDocType.privacy)),

      ShellRoute(
        builder: (context, state, child) => B2BShell(child: child),
        routes: [
          GoRoute(path: '/', builder: (c, s) => const B2BHomeScreen()),
          GoRoute(path: '/journal', builder: (c, s) => const JournalScreen()),
          GoRoute(path: '/tools', builder: (c, s) => const ToolsScreen()),
          GoRoute(path: '/profile', builder: (c, s) => const B2BProfileScreen()),
        ],
      ),
    ],
  );
}

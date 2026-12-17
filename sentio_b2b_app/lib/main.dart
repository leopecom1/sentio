import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sentio_b2b_app/config/theme.dart';
import 'package:sentio_b2b_app/config/constants.dart';
import 'package:sentio_b2b_app/config/router.dart';
import 'package:sentio_b2b_app/providers/app_provider.dart';
import 'package:sentio_b2b_app/services/b2b_service.dart';
import 'package:sentio_b2b_app/services/notification_service.dart';

/// B2Better para empresas: la misma base de la app Sentio, con el programa
/// de bienestar laboral (invitación, permisos, check-in, reloj, turnos).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await initializeDateFormatting('es');

  await Supabase.initialize(
    url: SentioConstants.supabaseUrl,
    anonKey: SentioConstants.supabaseAnonKey,
  );

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: SentioColors.background,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  final appProvider = AppProvider();
  await appProvider.initialize();

  final b2b = B2BService(Supabase.instance.client);
  await b2b.loadCompany();
  Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
    if (data.event == AuthChangeEvent.signedIn || data.event == AuthChangeEvent.signedOut) {
      await b2b.loadCompany();
    }
  });

  await NotificationService.instance.initialize();

  runApp(SentioB2BApp(appProvider: appProvider, b2b: b2b));
}

class SentioB2BApp extends StatefulWidget {
  final AppProvider appProvider;
  final B2BService b2b;
  const SentioB2BApp({super.key, required this.appProvider, required this.b2b});

  @override
  State<SentioB2BApp> createState() => _SentioB2BAppState();
}

class _SentioB2BAppState extends State<SentioB2BApp> {
  late final _router = createRouter(widget.appProvider, widget.b2b);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.appProvider),
        ChangeNotifierProvider.value(value: widget.b2b),
      ],
      child: MaterialApp.router(
        title: 'B2Better Empresas',
        debugShowCheckedModeBanner: false,
        theme: SentioTheme.light(),
        darkTheme: SentioTheme.dark(),
        themeMode: ThemeMode.light,
        routerConfig: _router,
        builder: (context, child) => DefaultTextStyle.merge(
          style: const TextStyle(fontFamilyFallback: ['NotoEmoji']),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:toastification/toastification.dart';

import 'core/config.dart';
import 'core/notifications.dart';
import 'core/router.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'features/auth/auth_pages.dart';
import 'features/client/notifications_page.dart' show openNotificationTarget;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppConfig.isConfigured) {
    runApp(const NotConfiguredPage());
    return;
  }
  await initializeDateFormatting('fr');
  Intl.defaultLocale = 'fr';

  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey);
  await NotificationCenter.init();
  onNotificationTap = (data) {
    final ctx = router.routerDelegate.navigatorKey.currentContext;
    if (ctx != null) openNotificationTarget(ctx, data);
  };
  await AppSession.instance.start();

  runApp(const GomaCashApp());
}

class GomaCashApp extends StatelessWidget {
  const GomaCashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ToastificationWrapper(
      child: MaterialApp.router(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        routerConfig: router,
        scaffoldMessengerKey: scaffoldMessengerKey,
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    );
  }
}

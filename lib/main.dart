import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
import 'core/l10n.dart';
import 'core/router.dart';
import 'core/theme/app_theme.dart';
import 'state/providers.dart';
import 'widgets/community_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep the browser URL in sync with context.push() so refresh/share work on web.
  GoRouter.optionURLReflectsImperativeAPIs = true;

  if (Env.hasBackend) {
    await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseAnonKey);
  } else {
    debugPrint('ToonBound: SUPABASE_URL / SUPABASE_ANON_KEY not set — running in browse-only mode.');
  }

  sharePlatform = (text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  };

  final prefs = await SharedPreferences.getInstance();
  await AppTheme.preloadFonts();
  final welcomeSeen = prefs.getBool('mv.welcomeSeen') ?? false;

  Widget app() => ProviderScope(
        // Screens expose explicit Retry buttons; don't hammer APIs with automatic retries.
        retry: (_, _) => null,
        overrides: [
          welcomeSeenProvider.overrideWith(() => WelcomeSeen(welcomeSeen)),
        ],
        child: const ToonBoundApp(),
      );

  // Crash reporting is opt-in at build time: only active when SENTRY_DSN is set.
  if (Env.sentryDsn.isEmpty) {
    runApp(app());
    return;
  }
  await SentryFlutter.init(
    (o) {
      o.dsn = Env.sentryDsn;
      o.sendDefaultPii = false; // no IPs, emails or usernames
      o.tracesSampleRate = 0.1;
      o.environment = kReleaseMode ? 'production' : 'debug';
      o.beforeSend = (event, hint) => event..user = null;
    },
    appRunner: () => runApp(SentryWidget(child: app())),
  );
}

class ToonBoundApp extends ConsumerWidget {
  const ToonBoundApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'ToonBound',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      locale: ref.watch(localeProvider),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        setCurrentL10n(AppLocalizations.of(context));
        // Rebuild every screen when the language changes (enum labels read [tr]).
        return KeyedSubtree(key: ValueKey(Localizations.localeOf(context)), child: child!);
      },
      routerConfig: router,
    );
  }
}

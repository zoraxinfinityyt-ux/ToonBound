import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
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

  runApp(ProviderScope(
    // Screens expose explicit Retry buttons; don't hammer APIs with automatic retries.
    retry: (_, _) => null,
    overrides: [
      welcomeSeenProvider.overrideWith(() => WelcomeSeen(welcomeSeen)),
    ],
    child: const ToonBoundApp(),
  ));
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
      routerConfig: router,
    );
  }
}

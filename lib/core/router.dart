import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models/manga.dart';
import '../features/auth/auth_screens.dart';
import '../features/auth/onboarding_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/community/community_screen.dart';
import '../features/community/compose_discussion_screen.dart';
import '../features/community/discussion_screen.dart';
import '../features/discover/browse_screen.dart';
import '../features/discover/discover_screen.dart';
import '../features/discover/search_screen.dart';
import '../features/home/home_screen.dart';
import '../features/library/library_screen.dart';
import '../features/manga/manga_details_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/profile/edit_profile_screen.dart';
import '../features/profile/follows_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile/settings_screen.dart';
import '../features/profile/account_screens.dart';
import '../features/legal/legal_screens.dart';
import '../features/library/import_screen.dart';
import '../features/moderation/moderation_screen.dart';
import '../features/shelves/shelves_screens.dart';
import '../features/library/wrapped_screen.dart';
import '../features/reviews/review_screens.dart';
import '../features/shell/app_shell.dart';
import '../state/providers.dart';
import '../features/messages/messages_screens.dart';

const _protected = ['/write-review', '/new-discussion', '/new-fan-art', '/messages', '/notifications', '/settings/profile', '/settings/blocked', '/moderation', '/import', '/shelves', '/wrapped', '/onboarding'];

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.listen(welcomeSeenProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final rootKey = GlobalKey<NavigatorState>();

  return GoRouter(
    navigatorKey: rootKey,
    initialLocation: '/',
    refreshListenable: refresh,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final s = ref.read(sessionProvider);
      final loc = state.matchedLocation;

      if (s.recovering && loc != '/auth/reset') return '/auth/reset';

      // Pages that must open directly, even on a first visit (the deletion page is linked from Google Play).
      final isAuthPage = loc.startsWith('/auth') || loc.startsWith('/legal') || loc == '/welcome' || loc == '/account/delete';
      if (s.phase == SessionPhase.guest) {
        if (!ref.read(welcomeSeenProvider) && !isAuthPage) return '/welcome';
        final needsAuth = _protected.any(loc.startsWith) || loc.endsWith('/edit');
        if (needsAuth) return '/auth/login?from=${Uri.encodeComponent(state.uri.toString())}';
        return null;
      }

      if (s.signedIn) {
        if (s.needsOnboarding && loc != '/onboarding' && !s.recovering) return '/onboarding';
        if ((loc == '/auth/login' || loc == '/auth/signup' || loc == '/welcome')) {
          final from = state.uri.queryParameters['from'];
          return (from != null && from.startsWith('/')) ? from : '/';
        }
      }
      return null;
    },
    errorBuilder: (context, state) => NotFoundScreen(path: state.uri.toString()),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/discover', builder: (_, _) => const DiscoverScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/library', builder: (_, _) => const LibraryScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/community', builder: (_, _) => const CommunityScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, _) => const MyProfileScreen())]),
        ],
      ),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(
        path: '/auth/login',
        builder: (_, s) => LoginScreen(from: s.uri.queryParameters['from']),
      ),
      GoRoute(path: '/auth/signup', builder: (_, _) => const SignUpScreen()),
      GoRoute(path: '/auth/forgot', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/auth/reset', builder: (_, _) => const ResetPasswordScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/manga/:id',
        pageBuilder: (_, s) => CustomTransitionPage(
          key: s.pageKey,
          child: MangaDetailsScreen(id: int.tryParse(s.pathParameters['id']!) ?? 0, initial: s.extra as Manga?),
          transitionDuration: const Duration(milliseconds: 320),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          transitionsBuilder: (_, a, _, child) => FadeTransition(
            opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.04), end: Offset.zero)
                  .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
              child: child,
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/manga/:id/reviews',
        builder: (_, s) => MangaReviewsScreen(mangaId: int.tryParse(s.pathParameters['id']!) ?? 0, manga: s.extra as Manga?),
      ),
      GoRoute(path: '/search', builder: (_, s) => SearchScreen(initialQuery: s.uri.queryParameters['q'])),
      GoRoute(path: '/browse', builder: (_, _) => const BrowseScreen()),
      GoRoute(
        path: '/genre/:genre',
        builder: (_, s) => BrowseScreen(genre: s.pathParameters['genre']),
      ),
      GoRoute(
        path: '/collection/:key',
        builder: (_, s) => CollectionScreen(collectionKey: s.pathParameters['key']!),
      ),
      GoRoute(path: '/write-review', builder: (_, s) => ComposeReviewScreen(manga: s.extra as Manga?)),
      GoRoute(path: '/review/:id', builder: (_, s) => ReviewDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(
        path: '/review/:id/edit',
        builder: (_, s) => ComposeReviewScreen(editId: s.pathParameters['id'], manga: s.extra as Manga?),
      ),
      GoRoute(path: '/new-discussion', builder: (_, s) => ComposeDiscussionScreen(manga: s.extra as Manga?)),
      GoRoute(path: '/new-fan-art', builder: (_, s) => ComposeDiscussionScreen(manga: s.extra as Manga?, fanArt: true)),
      GoRoute(path: '/discussion/:id', builder: (_, s) => DiscussionScreen(id: s.pathParameters['id']!)),
      GoRoute(
        path: '/discussion/:id/edit',
        builder: (_, s) => ComposeDiscussionScreen(editId: s.pathParameters['id']),
      ),
      GoRoute(path: '/u/:username', builder: (_, s) => UserProfileScreen(username: s.pathParameters['username']!)),
      GoRoute(
        path: '/u/:username/followers',
        builder: (_, s) => FollowsScreen(username: s.pathParameters['username']!, followers: true),
      ),
      GoRoute(
        path: '/u/:username/following',
        builder: (_, s) => FollowsScreen(username: s.pathParameters['username']!, followers: false),
      ),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/messages', builder: (_, _) => const MessagesScreen()),
      GoRoute(path: '/messages/:id', builder: (_, s) => ChatScreen(conversationId: s.pathParameters['id']!)),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/settings/profile', builder: (_, _) => const EditProfileScreen()),
      GoRoute(path: '/settings/blocked', builder: (_, _) => const BlockedUsersScreen()),
      GoRoute(path: '/import', builder: (_, _) => const ImportScreen()),
      GoRoute(path: '/shelves', builder: (_, _) => const ShelvesScreen()),
      GoRoute(path: '/wrapped', builder: (_, _) => const WrappedScreen()),
      GoRoute(path: '/shelf/:id', builder: (_, s) => ShelfScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/u/:username/shelves', builder: (_, s) => ShelvesScreen(username: s.pathParameters['username'])),
      // Public on purpose: linked from the Play Store listing as the account-deletion page.
      GoRoute(path: '/moderation', builder: (_, _) => const ModerationScreen()),
      GoRoute(path: '/account/delete', builder: (_, _) => const DeleteAccountScreen()),
      GoRoute(path: '/legal/terms', builder: (_, _) => const TermsScreen()),
      GoRoute(path: '/legal/privacy', builder: (_, _) => const PrivacyPolicyScreen()),
    ],
  );
});

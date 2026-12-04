# ToonBound

A manga and anime **discovery, collection, review and community** app built with Flutter + Supabase.
ToonBound deliberately does **not** host, scrape or display chapters or episodes — it's about finding,
organizing and talking about manga and anime. The full, current feature list is in [docs/FEATURES.md](docs/FEATURES.md).

- **Discover** — trending, data-driven shelves (Hidden Gems, Beginner Friendly, Completed…), 19 genres,
  combinable filters (genre, status, type, demographic, score, popularity, year) and 7 sort orders,
  debounced search across titles (English/romaji/Japanese/synonyms), authors and readers.
- **Manga details** — banner/cover art, synopsis, staff, tags (spoiler tags hidden), relations,
  similar titles, AniList score *and* ToonBound community score computed from real ratings.
- **Library** — Reading / Want to Read / Completed / Dropped with search, genre filter, 5 sorts,
  grid & list views, optimistic updates and undo. Chapter/volume progress, alerts when a title you
  track gets new chapters or volumes or finishes, offline-first start from a local cache, and
  import from AniList (username) or a MyAnimeList export file.
- **Shelves** — custom public/private lists (up to 50 × 500), reorderable, shown on profiles.
- **Year in review** — per-year stats, top genres, reader personality, shareable summary.
- **Ratings & reviews** — one rating per user per manga (DB-enforced), reviews with spoiler gating,
  likes, 4 sort orders, edit/delete, reporting.
- **Community** — discussions with categories, tags, attached manga, spoilers, up to 4 images,
  threaded replies, likes, trending/latest/most-liked/most-discussed, search, edit/delete, reporting,
  and a Following feed. Posts support **bold**, *italic*, `||inline spoilers||` and `@mentions`
  (which notify the mentioned reader).
- **Badges** — 11 tracks × 4 tiers computed in the database from real activity (private libraries stay private).
- **Safety** — reporting, blocking (enforced by RLS), a moderator queue with hide/remove/restore/
  dismiss/suspend and an audit log, suspended accounts can't post, terms acceptance at sign-up,
  in-app and web account deletion.
- **Languages** — English, Hindi (हिन्दी) and Japanese (日本語) for navigation, settings, sign-in,
  statuses and common states; switch in Settings → Language.
- **Profiles** — avatar upload, bio, favorite genres & manga, follow/followers, stats computed from data,
  public/private library, tabs for library/reviews/discussions.
- **Personalized Home** — greeting, featured carousel (rotates daily), recommendations from genre
  weights + ratings + library + AniList similarity, continue-exploring shelf, community activity.
- **Notifications** — likes, replies, reply-to-reply, follows; realtime unread badge; mark read/all; clear.
- **Auth** — sign up (live username availability), login, forgot/reset password, session persistence,
  optional 3-step onboarding that seeds personalization. Guests can browse; actions prompt sign-in.

## Architecture

```
lib/
  core/            env, errors, backend access, router (go_router), routes, theme tokens
  data/
    anilist/       AniList GraphQL client (cache, rate limit, dedup, stale-if-error) + query model
    models/        Manga, Profile, Review, Discussion, Reply, Notification…
    repositories/  Supabase repositories (auth, profile, library, ratings, community, reports)
  state/           Riverpod providers, paginated notifier, recommendation engine
  widgets/         design system: covers, rails, grids, states, sheets, community widgets
  features/        screens: home, discover, manga, library, reviews, community, profile, auth…
  l10n/            ARB translations (en, hi, ja) → generated AppLocalizations
supabase/migrations/               0001–0013, apply in order
docs/DEPLOY.md                     hosting, Sentry, push notifications, Play Store checklist
```

- **State**: Riverpod 3 (plain providers/notifiers, no codegen). Automatic provider retry is disabled —
  every error state has an explicit Retry.
- **Navigation**: `StatefulShellRoute.indexedStack` keeps each tab's stack alive. Bottom bar on phones,
  side rail on ≥720 px, extended rail on ≥1080 px. Content is width-capped on large screens.
- **Metadata**: [AniList GraphQL API](https://docs.anilist.co) — public, keyless, CORS-enabled.
  Adult titles are always filtered out. A slim copy of each manga a user interacts with is mirrored
  to `manga_cache` so library/review rows join without API calls.
- **Security**: RLS on every table. Like/reply counters, notifications and moderation fields are written
  only by `SECURITY DEFINER` triggers; protect-column triggers stop clients from forging them.
  Per-user write rate limits (posts, replies, reviews, reports) live in the database.

## Setup

### 1. Flutter
Flutter 3.44+ / Dart 3.12+.
```
flutter pub get
```

### 2. Supabase (required for accounts & community; discovery works without it)
1. Create a project at https://supabase.com.
2. **SQL Editor** → run `supabase/migrations/0001_init.sql` (tables, RLS, triggers, the `avatars`
   storage bucket, realtime for notifications), then `0002_hardening.sql` (locks trigger functions out of
   the RPC API, faster RLS policies, extra indexes), then `0003_counters_do_not_mark_edited.sql`
   (likes/replies no longer bump `updated_at`, so posts don't show as "edited"), then
   `0004_blocks_and_account_deletion.sql` (user blocking enforced by RLS, and `delete_my_account()`), then
   `0005`–`0013` in order (reading progress & update alerts, shelves, post images bucket, terms
   acceptance, mentions, moderation queue/actions/audit log, badge stats, suspended accounts). If the project holds tables from an older
   incompatible earlier build, `supabase/reset_previous_schema.sql` drops them first (destructive).
3. **Authentication → URL Configuration**
   - *Site URL*: your web origin (e.g. `http://localhost:5173` in development).
   - *Redirect URLs*: add `http://localhost:5173` and `io.toonbound.app://auth-callback`.
4. **Project Settings → API**: copy the Project URL and the **publishable / anon** key.
   (Never use the `service_role` key in the app.)
5. Copy `env.example.json` → `env.json` (git-ignored) and fill in the values.

### 3. Run
```
flutter run --dart-define-from-file=env.json            # device/emulator
flutter run -d chrome --dart-define-from-file=env.json  # web
flutter run -d windows --dart-define-from-file=env.json # desktop
```
Without `env.json` the app runs in **browse-only mode**: discovery and manga details work,
community features show a clear "backend not connected" state.

### 4. Moderation & safety
Promote a moderator in the SQL editor: `update profiles set role = 'moderator' where username = '…';`
Moderators get **Settings → Moderation queue**: reports grouped per post/profile, with Open,
Hide, Remove, Restore, Dismiss and Suspend. Every action is written to `moderation_actions`.
Reports on content its author deletes are closed automatically.

- **Blocking:** users block others from the ⋯ menu on posts or profiles. The database hides
  blocked users' reviews, discussions and replies (RLS), drops their notifications and removes
  follows in both directions. Manage in Settings → Blocked readers.
- **Account deletion:** Settings → Delete account, or the public page `/#/account/delete`
  (use this URL in the Play Console's "Delete account URL" field). It removes avatar files via
  the Storage API, then `delete_my_account()` deletes the auth user and everything cascades.

### 5. App icon & splash
Source artwork lives in `assets/branding/` (`icon.png`, `icon_foreground.png`, `splash.png`).
After changing it, regenerate:
```
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

## Testing
```
flutter analyze
flutter test
```
Unit tests cover AniList parsing, query building, caching/dedup, 429 retry, offline fallback,
library filtering/sorting, recommendation weights, pagination, validators, the MAL/AniList importer,
post markup, badges and localization. Widget tests cover the rating meter, spoiler gate, formatting
toolbar and empty/error states. Accessibility tests check 48dp tap targets, labeled controls and text
contrast in both themes, plus layout at 2× text size. CI (`.github/workflows/ci.yml`) runs analyze, tests and a
web build on every push and PR.

### Live end-to-end tests (real Supabase)
`test/live/backend_e2e_test.dart` drives the app's repositories and providers against a real project
with two pre-confirmed accounts: sign-in, onboarding, library, ratings, reviews, discussions, replies,
likes, follows, reports, notifications, stats, RLS ownership checks, blocking, mentions, post-image
upload and cleanup, shelves, badges, moderator-only RPCs and cleanup. It is tagged `live`.
```
flutter test --exclude-tags live                                         # offline suite
flutter test test/live --dart-define-from-file=test/live/live.local.json # live suite
```
`live.local.json` (git-ignored) contains `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `MV_TEST_EMAIL_1/2` and
`MV_TEST_PASSWORD_1/2`.

## Deploying
See [docs/DEPLOY.md](docs/DEPLOY.md) for a permanent web address (Cloudflare Pages / Netlify), Sentry,
push notifications and the Google Play checklist.

## Attribution
Manga metadata and cover art are provided by AniList. Respect the
[AniList API terms](https://anilist.gitbook.io/anilist-apiv2-docs/overview/terms-of-use) (non-commercial use,
rate limits).

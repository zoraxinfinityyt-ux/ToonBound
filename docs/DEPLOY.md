# Deploying ToonBound

Everything below needs accounts that only the project owner can create (hosting, Firebase,
Sentry, Google Play). The repo already contains the config; these are the remaining clicks.

## 1. Permanent web address

The local server and the `trycloudflare.com` tunnel are for testing only — the tunnel URL changes
every time it restarts. For a permanent address use either option (both have free tiers):

**Cloudflare Pages** (recommended)
1. Push the repo to GitHub, then Cloudflare dashboard → Workers & Pages → Create → Pages → connect the repo.
2. Build command: `bash tool/ci_build_web.sh` · Output directory: `build/web`.
3. Environment variables: `SUPABASE_URL`, `SUPABASE_ANON_KEY` (publishable key only), and optionally
   `SENTRY_DSN`, `SUPPORT_EMAIL`, `PUBLIC_WEB_URL`.
4. `web/_headers` is copied into the build and sets security and caching headers.

**Netlify**: `netlify.toml` is already set up. Import the repo and add the same environment variables.

After the first deploy, open Supabase → Authentication → URL Configuration:
- *Site URL*: `https://<your-domain>`
- *Redirect URLs*: add `https://<your-domain>` (keep `io.toonbound.app://auth-callback` for Android/iOS).

Production: `https://toonbound.zoraxinfinityyt.workers.dev` (Cloudflare Workers, deploys on every push to `main`).

Without these entries, confirmation and password-reset emails send people back to the wrong site.

## 2. Crash reporting (Sentry)

1. Create a free Sentry project (platform: Flutter) and copy its DSN.
2. Add `"SENTRY_DSN": "https://…"` to `env.json` (or the hosting environment variables).
3. Rebuild. Sentry stays completely off when the DSN is empty.

`sendDefaultPii` is off and the user is stripped from each event in `beforeSend`, so reports carry
no emails, usernames or IPs. Mention crash reporting in the Play Console's Data safety form
("Crash logs", not linked to identity).

## 3. Push notifications (needs a Firebase project)

In-app notifications are realtime already (Supabase Realtime + the bell badge). To get pushes while
the app is closed:

1. Create a Firebase project, add the Android app `io.toonbound.app`, and download `google-services.json`
   into `android/app/`.
2. `flutter pub add firebase_core firebase_messaging` and run `flutterfire configure`.
3. Add a `device_tokens (user_id uuid, token text, platform text, updated_at timestamptz)` table with
   owner-only RLS, and save the FCM token after sign-in.
4. Deploy a Supabase Edge Function that runs on an `INSERT` into `notifications` (Database Webhook)
   and sends to the recipient's tokens through the FCM HTTP v1 API, using a Firebase service account
   kept as an Edge Function secret, never in the app.
5. Android 13+: ask for the `POST_NOTIFICATIONS` permission from a clear in-app prompt
   (for example after the first follow or reply), not at launch.

## 4. Google Play checklist

- `flutter build appbundle --release --dart-define-from-file=env.json`. You need an upload keystore
  (`android/key.properties`, git-ignored) and the Android SDK licenses accepted (`flutter doctor --android-licenses`).
- **App access**: give reviewers a test account (a normal reader, not a moderator).
- **Delete account URL**: `https://<your-domain>/#/account/delete`.
- **Privacy policy URL**: `https://<your-domain>/#/legal/privacy`.
- **User-generated content**: reporting, blocking, moderation queue and terms acceptance at sign-up
  are all built in (Play's UGC policy requires these).
- **Data safety**: account info (email, username), user content (reviews, posts, images), app activity
  (library, ratings), crash logs if Sentry is on. Nothing is sold or shared for ads.
- **Content rating**: the app filters adult titles from AniList, but it has user-generated content
  with spoilers and discussion, so answer the questionnaire accordingly.

## 5. Moderators

Promote a trusted account from the Supabase SQL editor:

```sql
update public.profiles set role = 'moderator' where username = 'their_username';
```

Moderators then see **Settings → Moderation queue**.

#!/usr/bin/env bash
# Builds the release web app on a hosting provider (Netlify / Cloudflare Pages).
# Reads public build settings from environment variables; never put the
# Supabase service_role key here — only the publishable (anon) key.
set -euo pipefail

if ! command -v flutter >/dev/null 2>&1; then
  git clone --depth 1 -b stable https://github.com/flutter/flutter.git "$HOME/flutter"
  export PATH="$HOME/flutter/bin:$PATH"
fi

cat > env.json <<JSON
{
  "SUPABASE_URL": "${SUPABASE_URL:-}",
  "SUPABASE_ANON_KEY": "${SUPABASE_ANON_KEY:-}",
  "SENTRY_DSN": "${SENTRY_DSN:-}",
  "SUPPORT_EMAIL": "${SUPPORT_EMAIL:-}",
  "PUBLIC_WEB_URL": "${PUBLIC_WEB_URL:-}"
}
JSON

flutter config --no-analytics
flutter pub get
flutter build web --release --dart-define-from-file=env.json

# Publishing ToonBound on Google Play

Everything to upload is in this folder:

| File | Where it goes |
|---|---|
| `toonbound-1.2.0-2005.aab` | Testing / Production → Create release → App bundles |
| `icon_512.png` | Main store listing → App icon |
| `feature_graphic_1024x500.png` | Main store listing → Feature graphic |
| `1_welcome.png` … `8_profile.png` (1080 × 1920) | Main store listing → Phone screenshots, in this order |

The app targets Android 16 (API 36), Google's current requirement for new apps.
It asks for one permission only: internet.

---

## 0. The order Google makes you go in

New **personal** developer accounts can't publish to everyone straight away. Google requires a
**closed test with at least 12 testers who stay opted in for 14 days in a row**, and only then can
you apply for production. So:

1. Create the app and fill in **App content** (section 3) and the **store listing** (section 2).
2. Upload the bundle to **Closed testing**, add 12+ testers, roll it out.
3. Wait 14 days with the testers opted in. Ask them to actually open the app a few times.
4. **Apply for production** (Dashboard → "Apply for production"), answer the questions about the
   test, then release to production after approval.

Tip: testers need a Google account. Friends, classmates, or a manga/anime Discord all work.
Put their Gmail addresses in an email list on the Closed testing track, or use a Google Group.

---

## 1. Create the app

Play Console → **Create app**

- App name: **ToonBound**
- Default language: **English (United States)**
- App or game: **App**
- Free or paid: **Free**
- Tick the declarations (developer policies, US export laws) and create.

### App signing (important, read once)

When you upload the first bundle, Play asks how to sign the app. Pick the default:
**"Let Google manage and protect your app signing key."**

- Your existing ToonBound key (`C:\Users\saran\ToonBound-signing\toonbound-upload.jks`, also on
  `E:\` and Google Drive) becomes the **upload key**. The bundle in this folder is already signed with it.
- Side effect: phones that installed the **APK from the website** can't update to the Play version
  in place (different signature). They uninstall the website version once and install from Play.
  Accounts, libraries and chats are online, so nothing is lost.
- Once ToonBound is live on Play, switch the website download button to point at Play.

---

## 2. Main store listing

**App name** (30): `ToonBound: Manga & Anime`

**Short description** (80):
`Track, rate and discuss manga and anime. Share fan art and chat with fans.`

**Full description** (paste as is):

```
Find your next obsession.

ToonBound is the home for manga, manhwa, manhua and anime fans. Discover new series, keep your whole library in one place, rate and review what you read and watch, share fan art and talk theories with other fans. It's free, with no ads.

MANGA AND ANIME, ONE SWITCH
• Flip between manga and anime anywhere in the app
• Fresh picks every day, trending titles and "Airing this season"
• Browse by genre and mood, or filter by score, status, format, demographic and year
• Search by title (English, romaji or Japanese), author or reader

EVERYTHING ABOUT A SERIES
• Synopsis, tags, creators, related titles and recommendations
• AniList score plus the ToonBound community score
• Anime: season, studio, episodes, next-episode countdown, official trailer and where to watch legally

YOUR LIBRARY
• Reading, Want to Read, Completed, Dropped (Watching / Want to Watch for anime)
• Track chapters, volumes and episodes; get alerts when new ones come out
• Custom shelves, import from AniList or MyAnimeList, and your yearly Wrapped

COMMUNITY
• Write reviews with spoiler protection
• Start discussions with images, replies and @mentions
• Share fan art in the Fan Art gallery
• Direct messages: chat with fans you follow; anyone else sends a request you can accept or decline
• Earn profile badges as you read, watch and post

SAFE BY DESIGN
• Report and block anyone; active moderation
• Fan art is checked automatically for explicit content
• Your chats are private to the people in them

MADE FOR YOU
• English, हिन्दी and 日本語
• Dark and light themes
• Same account on your phone and in your browser

ToonBound does not host or show manga chapters or anime episodes. Title information and artwork come from AniList and belong to their rights holders.
```

- **App category:** Books & Reference (alternative: Comics)
- **Tags:** pick Comics, Anime, Books (whatever Play offers closest)
- **Email:** your support email (it is shown publicly)
- **Website:** https://toonbound.zoraxinfinityyt.workers.dev
- **Privacy policy:** https://toonbound.zoraxinfinityyt.workers.dev/privacy/

---

## 3. App content (Policy → App content)

### Privacy policy
`https://toonbound.zoraxinfinityyt.workers.dev/privacy/`

### App access
Choose **"All or some functionality is restricted"** and add instructions:

```
Browsing works without an account (tap "Explore as a guest").
To review signed-in features (library, reviews, discussions, fan art, direct messages),
use the test account below.
```

Then add a username and password. **Make a fresh account just for Google's reviewer** on the
website (Create free account), with an email you control and a strong password you don't use
anywhere else. Don't reuse your own account.

### Ads
**No, my app does not contain ads.**

### Content rating (IARC questionnaire)
- Category: **Social / Communication** (if asked, otherwise "All other app types")
- Violence, fear, sexuality, language, controlled substances, gambling: **No** for all
  (the app itself has none; it lists titles and cover art).
- **Users can interact / communicate with each other:** **Yes**
- **Users can share user-generated content:** **Yes** (reviews, posts, images, fan art, messages)
- **Shares the user's location with others:** **No**
- **Allows purchases of digital goods:** **No**
- **Unrestricted internet access / web browser:** **No**
Expected result: around Teen / 12+ because of user interaction.

### Target audience and content
- Target age groups: **13–15, 16–17, 18+** (do **not** select under 13).
- "Could your app unintentionally appeal to children?" **No.**
- This keeps ToonBound out of Google's Families program, which it doesn't qualify for.

### Data safety
"Does your app collect or share any of the required user data types?" **Yes.**
"Is all of the user data collected by your app encrypted in transit?" **Yes.**
"Do you provide a way for users to request that their data is deleted?" **Yes**
(in-app: Settings → Delete account, and on the web).

Data collected (none of it is **shared** with third parties, none is used for ads):

| Data type | Collected | Required? | Purpose |
|---|---|---|---|
| Personal info → **Email address** | Yes | Required | Account management |
| Personal info → **Name** (display name) | Yes | Optional | App functionality |
| Personal info → **User IDs** | Yes | Required | App functionality, Account management |
| Photos and videos → **Photos** | Yes | Optional | App functionality (avatars, post images, fan art) |
| Messages → **Other in-app messages** | Yes | Optional | App functionality (direct messages) |
| App activity → **Other user-generated content** | Yes | Optional | App functionality (reviews, posts, replies) |
| App activity → **App interactions** | Yes | Optional | App functionality, Personalization (library, ratings, follows) |

Not collected: location, contacts, financial info, health, files, audio, calendar, web history,
device IDs, crash logs (crash reporting is off in this build).

Notes for the "processed ephemerally / shared" questions:
- Fan art images are sent to Sightengine only to check them for explicit content. That counts as
  processing on your behalf (a service provider), which Google does **not** count as "sharing".

### Account deletion
- In the app: **Settings → Delete account**
- Web link for the form: `https://toonbound.zoraxinfinityyt.workers.dev/#/account/delete`
- What gets deleted: the profile and everything linked to it (library, ratings, reviews,
  discussions, replies, fan art, messages, images). Nothing is kept.

### Other declarations
- News app: **No** · Government app: **No** · Financial features: **None**
- Health: **None** · COVID-19 app: **No** · Data deletion: done above
- Advertising ID: **No** (the app doesn't use it)

### User-generated content (if asked)
ToonBound meets Google's UGC rules: terms must be accepted at sign-up, users can report any post,
profile or message, users can block others, a moderator queue removes content and suspends
accounts, and fan art is filtered automatically.

---

## 4. Release

1. **Testing → Closed testing → Create track** (or use the default "Closed testing - Alpha").
2. **Testers:** create an email list with 12+ Gmail addresses → Save.
3. **Create new release** → upload `toonbound-1.2.0-2005.aab` → accept Google-managed signing.
4. Release name: `1.2.0` · Release notes:
   ```
   Anime alongside manga, a Fan Art gallery with automatic content checks, and direct messages.
   ```
5. **Review release → Start rollout.** Google reviews it (usually a few hours to a few days).
6. Share the **opt-in link** (shown on the track's Testers tab) with your testers.
   They open it, tap "Become a tester", then install from Play.
7. After 14 days with 12+ testers opted in: **Dashboard → Apply for production**.

### Future updates
- Bump `version:` in `pubspec.yaml` (the number after `+` must always go up).
- `flutter build appbundle --release --dart-define-from-file=env.json`
- Upload `build/app/outputs/bundle/release/app-release.aab` as a new release.

---

## Things that can get a first submission rejected (and how ToonBound handles them)

- **Missing test account** → provide the reviewer account in App access.
- **Payments outside Google Play** → the tip jar is hidden in the Android app (website only).
- **Copyrighted artwork in screenshots** → screenshots show the app with AniList cover art, like
  other tracker apps. If Google objects, replace them with screenshots of screens without covers.
- **UGC without moderation** → reporting, blocking, moderation queue and auto fan-art filter exist.
- **Privacy policy mismatch** → the policy at /privacy/ matches the data safety answers above.

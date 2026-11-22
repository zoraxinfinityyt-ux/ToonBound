# Submitting ToonBound to the Galaxy Store

You need these files, all from this folder or from `release/`:

- **APK:** `release/toonbound-1.0.0-galaxy.apk` (universal, signed with the ToonBound release key)
- **Icon:** `images/icon_512.png`
- **Screenshots:** `images/1_welcome.png` to `images/6_search.png`
- **Cover image (if asked):** `images/banner_1920x1080.png`
- **Text:** copy each field from `LISTING.md`

## Steps

1. Open https://seller.samsungapps.com, go to **Apps**, then click **Add New Application**.
2. Choose **Android**, set the default language to **English**, and enter the app title **ToonBound**. Create the app.
3. **Binary tab**
   - Upload `toonbound-1.0.0-galaxy.apk`.
   - If it asks about devices, leave it on all supported devices.
   - If it asks for Google Mobile Services, answer **No**; ToonBound doesn't need them.
   - Save.
4. **App Information tab**
   - **Short and full description:** from `LISTING.md`.
   - **Icon:** `icon_512.png`.
   - **Screenshots:** the 6 PNGs, in the order of their numbers.
   - **Category:** Books & Reference.
   - **Age rating:** answer the questionnaire using the "Content rating answers" in `LISTING.md`. User-generated content is **Yes**.
   - **Privacy policy URL:** https://toonbound.zoraxinfinityyt.workers.dev/privacy/
   - **Support email:** your own email address.
   - **Website:** https://toonbound.zoraxinfinityyt.workers.dev
   - **Comments for certification:** paste the "Notes for the reviewer" from `LISTING.md`.
   - Save.
5. **Countries / Regions tab:** select all, or start with India only.
6. **Price tab:** Free.
7. Click **Submit**. Samsung usually reviews in 1–2 weeks and emails you the result.

## Later updates

1. Bump `version:` in `pubspec.yaml`, for example `1.0.1+2`. The `+2` must always go up.
2. Build with `flutter build apk --release --dart-define-from-file=env.json`.
3. In the Seller Portal, open the app, choose **Update**, and upload the new APK on the Binary tab.
4. Keep using the same signing key. If you lose it, the store won't accept updates.

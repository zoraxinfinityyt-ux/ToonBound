// Publishes the Android APKs for the /download/ page.
//
//   1. flutter build apk --release --split-per-abi --target-platform android-arm64,android-arm \
//        --dart-define-from-file=env.json          (signed with android/key.properties)
//   2. Supabase dashboard → Storage → releases → Upload the two files from release/
//      (toonbound-<version>-arm64.apk and toonbound-<version>-arm32.apk). The bucket is
//      public-read and has no upload policy, so uploads only happen from the dashboard.
//   3. node tool/release_android.mjs --skip-upload   (checks the files are live, writes release.json)
//   4. Commit web/download/release.json and push. Cloudflare redeploys the page.
//
// Version comes from pubspec.yaml. Files are never overwritten: bump the version
// in pubspec.yaml for every release.
import fs from 'node:fs';
import crypto from 'node:crypto';

const env = JSON.parse(fs.readFileSync('env.json', 'utf8'));
const version = fs.readFileSync('pubspec.yaml', 'utf8').match(/^version:\s*([\w.+-]+)/m)[1];
const name = version.split('+')[0];
const certSha256 = 'A4:0E:F8:65:A8:94:33:EB:56:C5:5D:9C:F1:CA:06:10:76:76:8F:E1:84:E7:C3:2D:9C:1C:DE:7A:4C:7A:DE:84';
const builds = {
  arm64: 'build/app/outputs/flutter-apk/app-arm64-v8a-release.apk',
  arm32: 'build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk',
};

const skipUpload = process.argv.includes('--skip-upload'); // files were uploaded via the Supabase dashboard
const files = {};
for (const [abi, path] of Object.entries(builds)) {
  const bytes = fs.readFileSync(path);
  const sha256 = crypto.createHash('sha256').update(bytes).digest('hex');
  const object = `toonbound-${name}-${abi}.apk`;
  if (!skipUpload) {
  const res = await fetch(`${env.SUPABASE_URL}/storage/v1/object/releases/${object}`, {
    method: 'POST',
    headers: {
      apikey: env.SUPABASE_ANON_KEY,
      Authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
      'Content-Type': 'application/vnd.android.package-archive',
      'Cache-Control': 'public, max-age=31536000, immutable',
      'x-upsert': 'false',
    },
    body: bytes,
  });
  if (!res.ok) throw new Error(`Upload of ${object} failed: ${res.status} ${await res.text()}`);
  }
  const url = `${env.SUPABASE_URL}/storage/v1/object/public/releases/${object}?download=ToonBound-${name}${abi === 'arm32' ? '-32bit' : ''}.apk`;
  if (skipUpload) {
    const head = await fetch(url.split('?')[0], { method: 'HEAD' });
    if (!head.ok) throw new Error(`${object} is not in the releases bucket yet (HTTP ${head.status})`);
    if (+head.headers.get('content-length') !== bytes.length) throw new Error(`${object} in the bucket differs from the local build`);
  }
  files[abi] = { url, bytes: bytes.length, sha256 };
  console.log(`${skipUpload ? "checked" : "uploaded"} ${object} (${(bytes.length / 1048576).toFixed(1)} MB) sha256=${sha256}`);
}

const release = { version: name, build: version, date: new Date().toISOString(), minAndroid: '7.0', certSha256, files };
fs.writeFileSync('web/download/release.json', JSON.stringify(release, null, 2) + '\n');
console.log('wrote web/download/release.json');

// Checks a fan art post's images with Sightengine and publishes, removes or
// queues it (see supabase/migrations/0017_fan_art.sql for the whole flow).
//
// Rule: suggestive art (ecchi, cleavage, swimwear) is fine; explicit content is not.
// Secrets (Supabase dashboard -> Edge Functions -> Secrets):
//   SIGHTENGINE_API_USER, SIGHTENGINE_API_SECRET
import { createClient } from 'npm:@supabase/supabase-js@2';

/** Sightengine nudity-2.1 intensity classes that get a post removed. */
export const BLOCKED_CLASSES = ['sexual_activity', 'sexual_display', 'erotica'] as const;
export const BLOCK_THRESHOLD = 0.5;

/** Highest blocked-class score in one Sightengine nudity result. */
export function explicitScore(nudity: Record<string, unknown>): number {
  return Math.max(...BLOCKED_CLASSES.map((k) => Number(nudity?.[k] ?? 0)));
}

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const POST_IMAGES = '/storage/v1/object/public/post-images/';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'POST only' }, 405);

  let id: string | undefined;
  try {
    id = (await req.json())?.discussion_id;
  } catch { /* handled below */ }
  if (typeof id !== 'string' || !/^[0-9a-f-]{36}$/i.test(id)) return json({ error: 'discussion_id required' }, 400);

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
  const { data: d, error } = await admin
    .from('discussions')
    .select('id, user_id, category, image_urls, art_status, moderation_status')
    .eq('id', id)
    .maybeSingle();
  if (error) return json({ error: error.message }, 500);
  // Only posts waiting for a check are processed, so repeated calls are harmless.
  if (!d || d.category !== 'fan_art' || d.art_status !== 'checking') return json({ art_status: d?.art_status ?? null });

  const setStatus = (patch: Record<string, unknown>) => admin.from('discussions').update(patch).eq('id', id);
  const user = Deno.env.get('SIGHTENGINE_API_USER');
  const secret = Deno.env.get('SIGHTENGINE_API_SECRET');
  const urls: string[] = d.image_urls ?? [];

  try {
    if (!user || !secret) {
      // Names only (never values), to spot a mistyped secret name.
      const similar = Object.keys(Deno.env.toObject()).filter((k) => /sight|engine/i.test(k));
      throw new Error(`Sightengine keys are not set (similar secret names: ${JSON.stringify(similar)})`);
    }
    const scores = [];
    for (const url of urls) {
      const q = new URLSearchParams({ models: 'nudity-2.1', api_user: user, api_secret: secret, url });
      const res = await fetch(`https://api.sightengine.com/1.0/check.json?${q}`);
      const body = await res.json();
      if (body.status !== 'success') throw new Error(`Sightengine: ${body.error?.message ?? res.status}`);
      const n = body.nudity ?? {};
      scores.push({
        explicit: explicitScore(n),
        sexual_activity: n.sexual_activity, sexual_display: n.sexual_display, erotica: n.erotica,
        very_suggestive: n.very_suggestive, suggestive: n.suggestive,
      });
    }
    const paths = urls.filter((u) => u.includes(POST_IMAGES)).map((u) => decodeURIComponent(u.split(POST_IMAGES)[1]));

    if (scores.some((s) => s.explicit >= BLOCK_THRESHOLD)) {
      await setStatus({ art_status: 'blocked', moderation_status: 'removed', art_scores: scores, image_urls: [] });
      if (paths.length) await admin.storage.from('post-images').remove(paths);
      return json({ art_status: 'blocked' });
    }

    // Approved: copy into the server-owned bucket so the images can't be swapped later.
    const approved: string[] = [];
    for (let i = 0; i < paths.length; i++) {
      const { data: file, error: dlErr } = await admin.storage.from('post-images').download(paths[i]);
      if (dlErr || !file) throw new Error(`download failed: ${dlErr?.message}`);
      const ext = paths[i].split('.').pop() ?? 'jpeg';
      const dest = `${d.user_id}/${id}/${Date.now()}-${i}.${ext}`;
      const { error: upErr } = await admin.storage.from('fan-art').upload(dest, file, { contentType: file.type || `image/${ext}` });
      if (upErr) throw new Error(`copy failed: ${upErr.message}`);
      approved.push(admin.storage.from('fan-art').getPublicUrl(dest).data.publicUrl);
    }
    await setStatus({
      art_status: 'approved',
      art_scores: scores,
      image_urls: approved,
      ...(d.moderation_status === 'hidden' ? { moderation_status: 'visible' } : {}),
    });
    if (paths.length) await admin.storage.from('post-images').remove(paths);
    return json({ art_status: 'approved' });
  } catch (e) {
    console.error('fan art check failed', id, e);
    await setStatus({ art_status: 'review' });
    return json({ art_status: 'review' });
  }
});

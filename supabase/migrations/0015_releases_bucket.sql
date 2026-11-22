-- 0015: public bucket that hosts the Android APKs linked from /download/.
-- Anyone can download; there is no upload policy, so files are added only from the
-- Supabase dashboard (Storage → releases). See tool/release_android.mjs.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('releases', 'releases', true, 52428800, array['application/vnd.android.package-archive'])
on conflict (id) do update
  set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;


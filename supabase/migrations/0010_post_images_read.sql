-- 0010: owners can list (and therefore remove) their own post images.
-- The bucket is public, so image URLs keep working for everyone; this policy
-- only governs the Storage API, and it doesn't let anyone enumerate other users' files.
create policy post_images_owner_read on storage.objects
  for select using (
    bucket_id = 'post-images' and (storage.foldername(name))[1] = (select auth.uid())::text
  );

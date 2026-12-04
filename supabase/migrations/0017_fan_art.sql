-- 0017: fan art posts with an automatic explicit-content check.
--
-- Fan art is a discussion with category 'fan_art' and 1-4 images. A new or
-- re-imaged fan art post starts hidden with art_status 'checking'. The
-- moderate-fan-art Edge Function scores each image with Sightengine and then:
--   approved -> images are copied into the server-owned fan-art bucket (so they
--               can't be swapped later) and the post becomes visible;
--   blocked  -> explicit content: post removed, images deleted;
--   review   -> the check could not run: stays hidden in the moderation queue.
-- Run as two statements: a new enum value can't be used in the same transaction.

alter type public.discussion_category add value if not exists 'fan_art';

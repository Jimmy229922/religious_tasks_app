insert into storage.buckets (id, name, public, allowed_mime_types, file_size_limit)
values (
  'garden-packs',
  'garden-packs',
  true,
  array['image/webp', 'application/json'],
  5242880
)
on conflict (id) do update
set public = true,
    allowed_mime_types = array['image/webp', 'application/json'],
    file_size_limit = 5242880;

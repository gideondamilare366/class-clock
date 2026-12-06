-- Restrict private bucket uploads to the file types required by Class Clock.
-- Storage MIME allowlists are defense in depth; future upload endpoints must
-- still validate file content and must not trust a client-supplied Content-Type.
do $guard$
begin
  if (select count(*) from storage.buckets
      where id in ('avatars', 'timetable-files', 'keynote-attachments')) <> 3 then
    raise exception 'Expected Class Clock Storage buckets are missing';
  end if;
end;
$guard$;

update storage.buckets
set public = false,
    file_size_limit = 5242880,
    allowed_mime_types = array[
      'image/jpeg',
      'image/png',
      'image/webp'
    ]::text[]
where id = 'avatars';

update storage.buckets
set public = false,
    file_size_limit = 10485760,
    allowed_mime_types = array[
      'application/pdf',
      'image/jpeg',
      'image/png',
      'image/webp'
    ]::text[]
where id = 'timetable-files';

update storage.buckets
set public = false,
    file_size_limit = 20971520,
    allowed_mime_types = array[
      'application/pdf',
      'image/jpeg',
      'image/png',
      'image/webp',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'text/csv',
      'text/plain'
    ]::text[]
where id = 'keynote-attachments';

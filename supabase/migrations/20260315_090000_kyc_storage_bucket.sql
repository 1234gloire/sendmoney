insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'kyc-documents',
  'kyc-documents',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'application/pdf']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "kyc_storage_insert_own" on storage.objects;
drop policy if exists "kyc_storage_select_own_or_backoffice" on storage.objects;
drop policy if exists "kyc_storage_delete_own_or_backoffice" on storage.objects;

create policy "kyc_storage_insert_own"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'kyc-documents'
  and auth.uid()::text = (storage.foldername(name))[1]
);

create policy "kyc_storage_select_own_or_backoffice"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'kyc-documents'
  and (
    auth.uid()::text = (storage.foldername(name))[1]
    or public._is_backoffice()
  )
);

create policy "kyc_storage_delete_own_or_backoffice"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'kyc-documents'
  and (
    auth.uid()::text = (storage.foldername(name))[1]
    or public._is_backoffice()
  )
);

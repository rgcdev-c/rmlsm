-- Allow public access to upload files to the bucket
DROP POLICY IF EXISTS "Auth Upload" ON storage.objects;
CREATE POLICY "Public Upload"
ON storage.objects FOR INSERT
WITH CHECK (
    bucket_id = 'lesson_attachments'
);

-- Allow public access to update/delete their own files
DROP POLICY IF EXISTS "Auth Update/Delete" ON storage.objects;
CREATE POLICY "Public Update/Delete"
ON storage.objects FOR ALL
USING (
    bucket_id = 'lesson_attachments'
);

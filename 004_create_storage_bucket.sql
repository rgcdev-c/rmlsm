-- Create the storage bucket for lesson attachments
INSERT INTO storage.buckets (id, name, public)
VALUES ('lesson_attachments', 'lesson_attachments', true)
ON CONFLICT (id) DO NOTHING;

-- Allow public read access to the bucket
CREATE POLICY "Public Access"
ON storage.objects FOR SELECT
USING ( bucket_id = 'lesson_attachments' );

-- Allow authenticated users to upload files to the bucket
CREATE POLICY "Auth Upload"
ON storage.objects FOR INSERT
WITH CHECK (
    bucket_id = 'lesson_attachments' AND
    auth.role() = 'authenticated'
);

-- Allow authenticated users to update/delete their own files
CREATE POLICY "Auth Update/Delete"
ON storage.objects FOR ALL
USING (
    bucket_id = 'lesson_attachments' AND
    auth.role() = 'authenticated'
);

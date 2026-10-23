-- Migration: Add is_archived column to courses table
ALTER TABLE courses ADD COLUMN IF NOT EXISTS is_archived BOOLEAN DEFAULT FALSE;

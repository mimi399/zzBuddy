-- Add image_url column to pets table
ALTER TABLE pets ADD COLUMN IF NOT EXISTS image_url VARCHAR(500) DEFAULT '';

-- Update existing pets to have empty image_url
UPDATE pets SET image_url = '' WHERE image_url IS NULL;

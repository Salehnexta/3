-- User Profiles Table for Personalization
CREATE TABLE IF NOT EXISTS user_profiles (
  user_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  first_name VARCHAR(100),
  preferred_title VARCHAR(20),
  specialization_sector VARCHAR(50),
  specialization_stage VARCHAR(30),
  specialization_region VARCHAR(50),
  communication_style VARCHAR(20) DEFAULT 'balanced',
  conversation_count INTEGER DEFAULT 0,
  last_interaction TIMESTAMP,
  last_topic TEXT,
  custom_notes TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Indexes for performance
CREATE INDEX IF NOT EXISTS idx_user_profiles_sector ON user_profiles(specialization_sector);
CREATE INDEX IF NOT EXISTS idx_user_profiles_region ON user_profiles(specialization_region);
CREATE INDEX IF NOT EXISTS idx_user_profiles_last_interaction ON user_profiles(last_interaction);

-- Trigger for updated_at
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_user_profiles_updated_at 
BEFORE UPDATE ON user_profiles 
FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Add metadata to documents
ALTER TABLE knowledge.documents 
ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}';

CREATE INDEX IF NOT EXISTS idx_documents_metadata 
ON knowledge.documents USING GIN(metadata);

CREATE INDEX IF NOT EXISTS idx_documents_specialty_region 
ON knowledge.documents(specialty, (metadata->>'region'));

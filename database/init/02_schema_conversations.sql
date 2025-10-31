-- NAE Schema: conversations
-- Purpose: Store user interactions, messages, context, and session data

CREATE SCHEMA IF NOT EXISTS conversations;

-- Table: conversations
CREATE TABLE conversations.conversations (
    conversation_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL,
    session_id VARCHAR(255) NOT NULL,
    title VARCHAR(500),
    domain VARCHAR(50) NOT NULL,
    specialty VARCHAR(50) NOT NULL,
    status VARCHAR(20) DEFAULT 'active' CHECK (status IN ('active', 'archived', 'deleted')),
    total_messages INTEGER DEFAULT 0 CHECK (total_messages >= 0),
    total_tokens INTEGER DEFAULT 0 CHECK (total_tokens >= 0),
    cost_usd DECIMAL(10,4) DEFAULT 0.0 CHECK (cost_usd >= 0),
    satisfaction_score DECIMAL(3,2) CHECK (satisfaction_score BETWEEN 1.00 AND 5.00),
    created_at TIMESTAMP DEFAULT NOW() NOT NULL,
    updated_at TIMESTAMP DEFAULT NOW() NOT NULL,
    last_activity_at TIMESTAMP DEFAULT NOW() NOT NULL
);

-- Table: messages
CREATE TABLE conversations.messages (
    message_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID NOT NULL REFERENCES conversations.conversations(conversation_id) ON DELETE CASCADE,
    role VARCHAR(20) NOT NULL CHECK (role IN ('user', 'assistant', 'system')),
    content TEXT NOT NULL,
    tokens_used INTEGER CHECK (tokens_used >= 0),
    cost_usd DECIMAL(10,6) DEFAULT 0.0 CHECK (cost_usd >= 0),
    response_time_ms INTEGER CHECK (response_time_ms >= 0),
    model_used VARCHAR(100),
    specialization_pack VARCHAR(100),
    created_at TIMESTAMP DEFAULT NOW() NOT NULL
);

-- Table: context_memory
CREATE TABLE conversations.context_memory (
    context_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID NOT NULL REFERENCES conversations.conversations(conversation_id) ON DELETE CASCADE,
    user_id UUID NOT NULL,
    context_type VARCHAR(50) NOT NULL CHECK (context_type IN ('user_preference', 'system_context', 'domain_knowledge')),
    context_key VARCHAR(255) NOT NULL,
    context_value JSONB NOT NULL,
    importance_score DECIMAL(3,2) DEFAULT 1.0 CHECK (importance_score BETWEEN 0.0 AND 1.0),
    expiry_date TIMESTAMP,
    access_count INTEGER DEFAULT 0 CHECK (access_count >= 0),
    last_accessed_at TIMESTAMP DEFAULT NOW() NOT NULL,
    created_at TIMESTAMP DEFAULT NOW() NOT NULL
);

-- Table: user_sessions
CREATE TABLE conversations.user_sessions (
    session_id VARCHAR(255) PRIMARY KEY,
    user_id UUID NOT NULL,
    ip_address INET,
    user_agent TEXT,
    language_preference VARCHAR(10) DEFAULT 'ar',
    tone_preference VARCHAR(20) DEFAULT 'professional' CHECK (tone_preference IN ('professional', 'casual', 'formal')),
    specialization_preference VARCHAR(50),
    last_interaction_at TIMESTAMP DEFAULT NOW() NOT NULL,
    expires_at TIMESTAMP NOT NULL,
    created_at TIMESTAMP DEFAULT NOW() NOT NULL,
    CONSTRAINT valid_session_expiry CHECK (expires_at > created_at)
);

-- Indexes
CREATE INDEX idx_conversations_user_id ON conversations.conversations(user_id);
CREATE INDEX idx_conversations_domain_specialty ON conversations.conversations(domain, specialty);
CREATE INDEX idx_conversations_status ON conversations.conversations(status) WHERE status = 'active';
CREATE INDEX idx_conversations_created_at ON conversations.conversations(created_at DESC);
CREATE INDEX idx_conversations_last_activity ON conversations.conversations(last_activity_at DESC);

CREATE INDEX idx_messages_conversation_id ON conversations.messages(conversation_id);
CREATE INDEX idx_messages_role_created_at ON conversations.messages(role, created_at DESC);
CREATE INDEX idx_messages_model_used ON conversations.messages(model_used) WHERE model_used IS NOT NULL;

CREATE INDEX idx_context_memory_conversation_id ON conversations.context_memory(conversation_id);
CREATE INDEX idx_context_memory_user_id ON conversations.context_memory(user_id);
CREATE INDEX idx_context_memory_type ON conversations.context_memory(context_type);
CREATE INDEX idx_context_memory_expiry ON conversations.context_memory(expiry_date) WHERE expiry_date IS NOT NULL;

CREATE INDEX idx_user_sessions_user_id ON conversations.user_sessions(user_id);
CREATE INDEX idx_user_sessions_expires ON conversations.user_sessions(expires_at);

-- Triggers
CREATE TRIGGER update_conversations_timestamp
    BEFORE UPDATE ON conversations.conversations
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- Comments
COMMENT ON SCHEMA conversations IS 'User conversations, messages, context, and sessions';
COMMENT ON TABLE conversations.conversations IS 'Main conversation records';
COMMENT ON TABLE conversations.messages IS 'Individual messages within conversations';
COMMENT ON TABLE conversations.context_memory IS 'Contextual memory for personalization';
COMMENT ON TABLE conversations.user_sessions IS 'Active user sessions and preferences';

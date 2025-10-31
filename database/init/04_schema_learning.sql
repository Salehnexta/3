-- NAE Schema: learning
-- Purpose: Feedback, evaluations, optimizations

CREATE SCHEMA IF NOT EXISTS learning;

CREATE TABLE learning.conversation_feedback (
    feedback_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID,
    message_id UUID,
    user_id UUID NOT NULL,
    feedback_type VARCHAR(30) NOT NULL,
    rating INTEGER CHECK (rating BETWEEN 1 AND 5),
    thumbs_up BOOLEAN,
    thumbs_down BOOLEAN,
    text_feedback TEXT,
    correction_suggestion TEXT,
    helpfulness_score DECIMAL(3,2),
    accuracy_score DECIMAL(3,2),
    completeness_score DECIMAL(3,2),
    relevance_score DECIMAL(3,2),
    professionalism_score DECIMAL(3,2),
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE learning.evaluator_scores (
    eval_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID,
    message_id UUID,
    evaluator_type VARCHAR(30) NOT NULL,
    hallucination_score DECIMAL(3,2),
    source_credibility_score DECIMAL(3,2),
    response_quality_score DECIMAL(3,2),
    coverage_score DECIMAL(3,2),
    tone_compliance_score DECIMAL(3,2),
    overall_score DECIMAL(3,2),
    eval_details JSONB DEFAULT '{}',
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE learning.bandit_policies (
    policy_id VARCHAR(100) NOT NULL,
    policy_type VARCHAR(30) NOT NULL,
    domain VARCHAR(50) NOT NULL,
    variant_name VARCHAR(100) NOT NULL,
    variant_config JSONB NOT NULL,
    success_rate DECIMAL(5,4) DEFAULT 0.0000,
    sample_size INTEGER DEFAULT 0,
    last_updated_at TIMESTAMP DEFAULT NOW(),
    confidence_level DECIMAL(3,2) DEFAULT 0.95,
    is_active BOOLEAN DEFAULT TRUE,
    rollout_percentage DECIMAL(5,2) DEFAULT 0.00,
    created_at TIMESTAMP DEFAULT NOW(),
    PRIMARY KEY (policy_id, domain)
);

CREATE TABLE learning.optimization_log (
    log_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    conversation_id UUID,
    user_id UUID NOT NULL,
    policy_id VARCHAR(100) NOT NULL,
    policy_change VARCHAR(50) NOT NULL,
    old_config JSONB,
    new_config JSONB,
    impact_assessment JSONB DEFAULT '{}',
    performance_metrics JSONB DEFAULT '{}',
    deployment_status VARCHAR(20) DEFAULT 'deployed',
    triggered_by VARCHAR(50) NOT NULL,
    deployment_percentage DECIMAL(5,2) DEFAULT 5.00,
    rollback_triggered BOOLEAN DEFAULT FALSE,
    reason_for_change TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Indexes
CREATE INDEX idx_feedback_conversation ON learning.conversation_feedback(conversation_id);
CREATE INDEX idx_evaluator_scores_message ON learning.evaluator_scores(message_id);
CREATE INDEX idx_bandit_policies_domain ON learning.bandit_policies(domain, policy_type);

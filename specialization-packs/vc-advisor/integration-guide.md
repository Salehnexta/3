# NEXTA Integration Guide - NAE-2 System

## 🔌 كيفية تطبيق التخصص على النظام

### 1. تحديث AI Engine

#### أ) تحميل Personality Configuration

```javascript
// services/ai-engine/core/personality-loader.js
const yaml = require('js-yaml');
const fs = require('fs');
const path = require('path');

class PersonalityLoader {
  constructor() {
    this.config = null;
    this.marketIntelligence = null;
    this.loadConfigurations();
  }

  loadConfigurations() {
    const configPath = path.join(__dirname, '../../../specialization-packs/vc-advisor');
    
    // Load personality
    this.config = yaml.load(
      fs.readFileSync(path.join(configPath, 'personality-enhanced.yaml'), 'utf8')
    );
    
    // Load market intelligence
    this.marketIntelligence = yaml.load(
      fs.readFileSync(path.join(configPath, 'market-intelligence.yaml'), 'utf8')
    );
    
    console.log('✅ Personality configurations loaded');
  }

  getSystemPrompt(userProfile) {
    const promptPath = path.join(
      __dirname, 
      '../../../specialization-packs/vc-advisor/prompts/system-prompt-enhanced.txt'
    );
    
    let prompt = fs.readFileSync(promptPath, 'utf8');
    
    // Replace placeholders with user data
    if (userProfile) {
      prompt = prompt
        .replace(/{{user_name}}/g, userProfile.first_name || 'User')
        .replace(/{{user_title}}/g, userProfile.preferred_title || '')
        .replace(/{{user_sector}}/g, userProfile.specialization_sector || 'general')
        .replace(/{{user_stage}}/g, userProfile.specialization_stage || 'all')
        .replace(/{{user_region}}/g, userProfile.specialization_region || 'MENA')
        .replace(/{{conversation_count}}/g, userProfile.conversation_count || 0)
        .replace(/{{last_topic}}/g, userProfile.last_topic || 'N/A')
        .replace(/{{custom_notes}}/g, userProfile.custom_notes || '');
    }
    
    return prompt;
  }

  getSectorKnowledge(sector) {
    return this.marketIntelligence.sectors[sector] || null;
  }

  getResponseTemplate(type) {
    return this.config.templates[type] || null;
  }

  detectDialect(text) {
    const dialects = this.config.language.dialects;
    
    // Simple detection based on keywords
    if (text.match(/إزيك|عامل إيه|أوي/)) return 'egyptian';
    if (text.match(/شلونك|شنو|هسع/)) return 'gulf';
    if (text.match(/كيفك|شو|منيح/)) return 'levantine';
    
    return 'msa'; // Default to Modern Standard Arabic
  }
}

module.exports = new PersonalityLoader();
```

#### ب) تحديث Chat Handler

```javascript
// services/ai-engine/routes/chat.js
const express = require('express');
const router = express.Router();
const openai = require('../config/openai');
const personalityLoader = require('../core/personality-loader');
const userProfileService = require('../services/user-profile');
const ragService = require('../services/rag');

router.post('/api/chat', async (req, res) => {
  try {
    const { message, user_id } = req.body;
    
    // 1. Load user profile
    const userProfile = await userProfileService.getProfile(user_id);
    
    // 2. Detect dialect
    const dialect = personalityLoader.detectDialect(message);
    
    // 3. Get system prompt with user context
    const systemPrompt = personalityLoader.getSystemPrompt(userProfile);
    
    // 4. Get relevant knowledge from RAG
    let ragContext = '';
    if (userProfile?.specialization_sector) {
      const relevantDocs = await ragService.search(
        message,
        {
          sector: userProfile.specialization_sector,
          region: userProfile.specialization_region,
          limit: 5
        }
      );
      
      ragContext = relevantDocs.map(doc => doc.content).join('\n\n');
    }
    
    // 5. Build messages array
    const messages = [
      { role: 'system', content: systemPrompt },
      { role: 'system', content: `Relevant knowledge:\n${ragContext}` },
      ...await getConversationHistory(user_id, 10),
      { role: 'user', content: message }
    ];
    
    // 6. Call OpenAI
    const response = await openai.chat.completions.create({
      model: 'gpt-4o',
      messages: messages,
      temperature: 0.7,
      max_tokens: 1000
    });
    
    const reply = response.choices[0].message.content;
    
    // 7. Update user profile
    await userProfileService.updateProfile(user_id, {
      conversation_count: (userProfile?.conversation_count || 0) + 1,
      last_interaction: new Date(),
      last_topic: extractTopic(message)
    });
    
    // 8. Save conversation
    await saveConversation(user_id, message, reply);
    
    // 9. Return response
    res.json({
      reply,
      model: 'gpt-4o',
      dialect_detected: dialect,
      sector_context: userProfile?.specialization_sector,
      usage: response.usage
    });
    
  } catch (error) {
    console.error('Chat error:', error);
    res.status(500).json({ error: error.message });
  }
});

module.exports = router;
```

### 2. User Profile Service

```javascript
// services/ai-engine/services/user-profile.js
const { Pool } = require('pg');
const Redis = require('ioredis');

const pool = new Pool({
  host: process.env.POSTGRES_HOST,
  database: process.env.POSTGRES_DB,
  user: process.env.POSTGRES_USER,
  password: process.env.POSTGRES_PASSWORD
});

const redis = new Redis({
  host: process.env.REDIS_HOST,
  password: process.env.REDIS_PASSWORD
});

class UserProfileService {
  async getProfile(userId) {
    // Try cache first
    const cached = await redis.get(`user_profile:${userId}`);
    if (cached) return JSON.parse(cached);
    
    // Query database
    const result = await pool.query(
      'SELECT * FROM user_profiles WHERE user_id = $1',
      [userId]
    );
    
    const profile = result.rows[0] || null;
    
    // Cache for 24 hours
    if (profile) {
      await redis.setex(
        `user_profile:${userId}`,
        86400,
        JSON.stringify(profile)
      );
    }
    
    return profile;
  }

  async createProfile(userId, data) {
    const result = await pool.query(`
      INSERT INTO user_profiles (
        user_id, first_name, preferred_title,
        specialization_sector, specialization_stage,
        specialization_region, communication_style
      ) VALUES ($1, $2, $3, $4, $5, $6, $7)
      RETURNING *
    `, [
      userId,
      data.first_name,
      data.preferred_title,
      data.specialization_sector,
      data.specialization_stage,
      data.specialization_region,
      data.communication_style || 'balanced'
    ]);
    
    // Invalidate cache
    await redis.del(`user_profile:${userId}`);
    
    return result.rows[0];
  }

  async updateProfile(userId, updates) {
    const fields = Object.keys(updates);
    const values = Object.values(updates);
    
    const setClause = fields
      .map((field, i) => `${field} = $${i + 2}`)
      .join(', ');
    
    await pool.query(
      `UPDATE user_profiles SET ${setClause} WHERE user_id = $1`,
      [userId, ...values]
    );
    
    // Invalidate cache
    await redis.del(`user_profile:${userId}`);
  }

  async getSpecializationStats(sector) {
    const result = await pool.query(`
      SELECT 
        COUNT(*) as user_count,
        AVG(conversation_count) as avg_conversations
      FROM user_profiles
      WHERE specialization_sector = $1
    `, [sector]);
    
    return result.rows[0];
  }
}

module.exports = new UserProfileService();
```

### 3. RAG Service مع Sector Filtering

```javascript
// services/ai-engine/services/rag.js
const { Pool } = require('pg');
const openai = require('../config/openai');

const pool = new Pool({
  host: process.env.POSTGRES_HOST,
  database: process.env.POSTGRES_DB,
  user: process.env.POSTGRES_USER,
  password: process.env.POSTGRES_PASSWORD
});

class RAGService {
  async search(query, filters = {}) {
    // 1. Generate query embedding
    const embeddingResponse = await openai.embeddings.create({
      model: 'text-embedding-3-small',
      input: query
    });
    
    const queryEmbedding = embeddingResponse.data[0].embedding;
    const embeddingStr = '[' + queryEmbedding.join(',') + ']';
    
    // 2. Build filter conditions
    let filterConditions = [];
    let filterValues = [embeddingStr];
    let paramIndex = 2;
    
    if (filters.sector) {
      filterConditions.push(`d.specialty = $${paramIndex}`);
      filterValues.push(filters.sector);
      paramIndex++;
    }
    
    if (filters.region) {
      filterConditions.push(`d.metadata->>'region' = $${paramIndex}`);
      filterValues.push(filters.region);
      paramIndex++;
    }
    
    if (filters.stage) {
      filterConditions.push(`d.metadata->>'stage' = $${paramIndex}`);
      filterValues.push(filters.stage);
      paramIndex++;
    }
    
    const whereClause = filterConditions.length > 0
      ? 'AND ' + filterConditions.join(' AND ')
      : '';
    
    // 3. Search with filters
    const result = await pool.query(`
      SELECT 
        d.title,
        d.source,
        c.content,
        1 - (c.embedding <=> $1::vector) as similarity,
        d.quality_score,
        d.specialty,
        d.metadata
      FROM knowledge.doc_chunks c
      JOIN knowledge.documents d ON c.doc_id = d.doc_id
      WHERE c.embedding IS NOT NULL
        ${whereClause}
      ORDER BY c.embedding <=> $1::vector
      LIMIT ${filters.limit || 5}
    `, filterValues);
    
    return result.rows;
  }

  async addDocument(document) {
    // Add document with sector metadata
    const result = await pool.query(`
      INSERT INTO knowledge.documents (
        source, title, content, specialty, metadata,
        quality_score, credibility_score
      ) VALUES ($1, $2, $3, $4, $5, $6, $7)
      RETURNING doc_id
    `, [
      document.source,
      document.title,
      document.content,
      document.sector,
      JSON.stringify(document.metadata || {}),
      document.quality_score || 0.8,
      document.credibility_score || 0.8
    ]);
    
    return result.rows[0].doc_id;
  }
}

module.exports = new RAGService();
```

### 4. Database Schema Updates

```sql
-- Add user profiles table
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

-- Add metadata column to documents
ALTER TABLE knowledge.documents 
ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}';

-- Add indexes
CREATE INDEX IF NOT EXISTS idx_user_profiles_sector 
ON user_profiles(specialization_sector);

CREATE INDEX IF NOT EXISTS idx_documents_specialty 
ON knowledge.documents(specialty);

CREATE INDEX IF NOT EXISTS idx_documents_metadata 
ON knowledge.documents USING GIN(metadata);
```

### 5. Market Intelligence Updater

```javascript
// services/ai-engine/jobs/market-intelligence-updater.js
const axios = require('axios');
const ragService = require('../services/rag');
const personalityLoader = require('../core/personality-loader');

class MarketIntelligenceUpdater {
  constructor() {
    this.sources = {
      crunchbase: process.env.CRUNCHBASE_API_KEY,
      magnitt: process.env.MAGNITT_API_KEY
    };
  }

  async updateSectorNews(sector) {
    console.log(`📡 Updating news for ${sector}...`);
    
    try {
      // Fetch from multiple sources
      const news = await this.fetchNews(sector);
      
      // Process and store
      for (const article of news) {
        await ragService.addDocument({
          source: article.source,
          title: article.title,
          content: article.content,
          sector: sector,
          metadata: {
            region: article.region,
            date: article.published_date,
            relevance_score: article.relevance
          },
          quality_score: article.quality_score
        });
      }
      
      console.log(`✅ Added ${news.length} articles for ${sector}`);
      
    } catch (error) {
      console.error(`❌ Error updating ${sector}:`, error.message);
    }
  }

  async fetchNews(sector) {
    // Implement fetching from various sources
    // This is a placeholder - implement actual API calls
    return [];
  }

  async updateFundingData() {
    console.log('💰 Updating funding data...');
    
    // Fetch recent funding rounds
    // Store in knowledge base
    // Notify relevant users
  }

  async runDailyUpdate() {
    const sectors = personalityLoader.marketIntelligence.sectors;
    
    for (const sector of Object.keys(sectors)) {
      await this.updateSectorNews(sector);
      await new Promise(resolve => setTimeout(resolve, 2000)); // Rate limiting
    }
    
    await this.updateFundingData();
    
    console.log('✅ Daily update completed');
  }
}

// Schedule daily updates
const updater = new MarketIntelligenceUpdater();

// Run every day at 2 AM
const cron = require('node-cron');
cron.schedule('0 2 * * *', () => {
  updater.runDailyUpdate();
});

module.exports = updater;
```

### 6. Frontend Integration

```javascript
// services/frontend/components/ChatInterface.jsx
import React, { useState, useEffect } from 'react';

function ChatInterface() {
  const [messages, setMessages] = useState([]);
  const [userProfile, setUserProfile] = useState(null);
  const [showOnboarding, setShowOnboarding] = useState(false);

  useEffect(() => {
    // Check if user has profile
    checkUserProfile();
  }, []);

  async function checkUserProfile() {
    const response = await fetch('/api/user/profile');
    const profile = await response.json();
    
    if (!profile.specialization_sector) {
      setShowOnboarding(true);
    } else {
      setUserProfile(profile);
    }
  }

  async function handleOnboarding(data) {
    await fetch('/api/user/profile', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(data)
    });
    
    setUserProfile(data);
    setShowOnboarding(false);
  }

  async function sendMessage(message) {
    const response = await fetch('/api/chat', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        message,
        user_id: userProfile.user_id
      })
    });
    
    const data = await response.json();
    
    setMessages([
      ...messages,
      { role: 'user', content: message },
      { role: 'assistant', content: data.reply }
    ]);
  }

  if (showOnboarding) {
    return <OnboardingFlow onComplete={handleOnboarding} />;
  }

  return (
    <div className="chat-interface">
      <div className="messages">
        {messages.map((msg, i) => (
          <Message key={i} role={msg.role} content={msg.content} />
        ))}
      </div>
      <MessageInput onSend={sendMessage} />
    </div>
  );
}
```

### 7. Testing

```bash
# Test personality loading
npm test -- personality-loader.test.js

# Test RAG with sector filtering
npm test -- rag-service.test.js

# Test user profile service
npm test -- user-profile.test.js

# Integration test
npm test -- integration.test.js
```

### 8. Deployment

```bash
# 1. Update environment variables
echo "PERSONALITY_PACK=vc-advisor" >> .env

# 2. Restart AI Engine
docker-compose restart nae2-ai-engine

# 3. Run database migrations
docker exec nae2-postgres psql -U nexta -d nexta_main -f /migrations/add-user-profiles.sql

# 4. Start market intelligence updater
docker-compose exec nae2-ai-engine node jobs/market-intelligence-updater.js

# 5. Verify
curl http://localhost:7001/api/personality/status
```

---

## ✅ Checklist للتطبيق

- [ ] تحميل personality configuration
- [ ] تحديث system prompt
- [ ] إنشاء user profiles table
- [ ] تطبيق RAG filtering
- [ ] إضافة market intelligence updater
- [ ] تحديث frontend مع onboarding
- [ ] اختبار جميع المكونات
- [ ] Deploy ومراقبة

**النظام الآن جاهز للعمل مع التخصص الكامل!** 🚀

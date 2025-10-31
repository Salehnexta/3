# ✅ قائمة التطبيق - NEXTA Enhanced System

## 🎯 الملفات والحاويات المطلوب تعديلها

---

## 1️⃣ قاعدة البيانات (PostgreSQL)

### الحاوية: `nae2-postgres`

#### أ) إضافة جدول User Profiles

```sql
-- File: database/init/08_user_profiles.sql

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

-- Indexes
CREATE INDEX idx_user_profiles_sector ON user_profiles(specialization_sector);
CREATE INDEX idx_user_profiles_region ON user_profiles(specialization_region);
CREATE INDEX idx_user_profiles_last_interaction ON user_profiles(last_interaction);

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
```

#### ب) تحديث جدول Documents

```sql
-- File: database/init/09_documents_metadata.sql

-- Add metadata column if not exists
ALTER TABLE knowledge.documents 
ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}';

-- Add indexes
CREATE INDEX IF NOT EXISTS idx_documents_metadata 
ON knowledge.documents USING GIN(metadata);

CREATE INDEX IF NOT EXISTS idx_documents_specialty_region 
ON knowledge.documents(specialty, (metadata->>'region'));
```

#### ✅ الإجراء:
```bash
# 1. إنشاء الملفات
cd /Users/s-nexta/Desktop/NAE-2/database/init/

# 2. تطبيق على قاعدة البيانات الحالية
docker exec nae2-postgres psql -U nexta -d nexta_main -f /docker-entrypoint-initdb.d/08_user_profiles.sql
docker exec nae2-postgres psql -U nexta -d nexta_main -f /docker-entrypoint-initdb.d/09_documents_metadata.sql

# 3. التحقق
docker exec nae2-postgres psql -U nexta -d nexta_main -c "\d user_profiles"
```

---

## 2️⃣ AI Engine Service

### الحاوية: `nae2-ai-engine`

#### أ) إضافة Personality Loader

**ملف جديد:** `services/ai-engine/core/personality-loader.js`

```javascript
const yaml = require('js-yaml');
const fs = require('fs');
const path = require('path');

class PersonalityLoader {
  constructor() {
    this.config = null;
    this.marketIntelligence = null;
    this.systemPrompt = null;
    this.loadConfigurations();
  }

  loadConfigurations() {
    const basePath = path.join(__dirname, '../../../specialization-packs/vc-advisor');
    
    try {
      // Load personality config
      this.config = yaml.load(
        fs.readFileSync(path.join(basePath, 'personality-enhanced.yaml'), 'utf8')
      );
      
      // Load market intelligence
      this.marketIntelligence = yaml.load(
        fs.readFileSync(path.join(basePath, 'market-intelligence.yaml'), 'utf8')
      );
      
      // Load system prompt template
      this.systemPrompt = fs.readFileSync(
        path.join(basePath, 'prompts/system-prompt-enhanced.txt'),
        'utf8'
      );
      
      console.log('✅ Personality configurations loaded successfully');
    } catch (error) {
      console.error('❌ Error loading personality configs:', error);
      throw error;
    }
  }

  getSystemPrompt(userProfile = {}) {
    let prompt = this.systemPrompt;
    
    // Replace placeholders
    const replacements = {
      '{{user_name}}': userProfile.first_name || 'User',
      '{{user_title}}': userProfile.preferred_title || '',
      '{{user_sector}}': userProfile.specialization_sector || 'general',
      '{{user_stage}}': userProfile.specialization_stage || 'all',
      '{{user_region}}': userProfile.specialization_region || 'MENA',
      '{{conversation_count}}': userProfile.conversation_count || 0,
      '{{last_topic}}': userProfile.last_topic || 'N/A',
      '{{custom_notes}}': userProfile.custom_notes || ''
    };
    
    Object.entries(replacements).forEach(([key, value]) => {
      prompt = prompt.replace(new RegExp(key, 'g'), value);
    });
    
    return prompt;
  }

  getSectorKnowledge(sector) {
    return this.marketIntelligence?.sectors?.[sector] || null;
  }

  detectDialect(text) {
    const dialects = this.config.language.dialects;
    
    if (text.match(/إزيك|عامل إيه|أوي|دي|ده/i)) return 'egyptian';
    if (text.match(/شلونك|شنو|هسع|وين/i)) return 'gulf';
    if (text.match(/كيفك|شو|منيح|هيك/i)) return 'levantine';
    
    return 'msa';
  }

  getResponseLength(questionComplexity) {
    const guidelines = this.config.response_length;
    
    if (questionComplexity === 'simple') return guidelines.simple_question;
    if (questionComplexity === 'medium') return guidelines.medium_question;
    if (questionComplexity === 'complex') return guidelines.complex_question;
    
    return guidelines.medium_question;
  }
}

module.exports = new PersonalityLoader();
```

#### ب) إضافة User Profile Service

**ملف جديد:** `services/ai-engine/services/user-profile.js`

```javascript
const { Pool } = require('pg');
const Redis = require('ioredis');

const pool = new Pool({
  host: process.env.POSTGRES_HOST || 'nae2-postgres',
  database: process.env.POSTGRES_DB || 'nexta_main',
  user: process.env.POSTGRES_USER || 'nexta',
  password: process.env.POSTGRES_PASSWORD,
  port: 5432
});

const redis = new Redis({
  host: process.env.REDIS_HOST || 'nae2-redis',
  password: process.env.REDIS_PASSWORD,
  port: 6379
});

class UserProfileService {
  async getProfile(userId) {
    try {
      // Try cache first
      const cached = await redis.get(`user_profile:${userId}`);
      if (cached) {
        return JSON.parse(cached);
      }
      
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
    } catch (error) {
      console.error('Error getting user profile:', error);
      return null;
    }
  }

  async createProfile(userId, data) {
    try {
      const result = await pool.query(`
        INSERT INTO user_profiles (
          user_id, first_name, preferred_title,
          specialization_sector, specialization_stage,
          specialization_region, communication_style
        ) VALUES ($1, $2, $3, $4, $5, $6, $7)
        ON CONFLICT (user_id) DO UPDATE SET
          first_name = EXCLUDED.first_name,
          preferred_title = EXCLUDED.preferred_title,
          specialization_sector = EXCLUDED.specialization_sector,
          specialization_stage = EXCLUDED.specialization_stage,
          specialization_region = EXCLUDED.specialization_region,
          communication_style = EXCLUDED.communication_style
        RETURNING *
      `, [
        userId,
        data.first_name,
        data.preferred_title || null,
        data.specialization_sector,
        data.specialization_stage,
        data.specialization_region,
        data.communication_style || 'balanced'
      ]);
      
      // Invalidate cache
      await redis.del(`user_profile:${userId}`);
      
      return result.rows[0];
    } catch (error) {
      console.error('Error creating user profile:', error);
      throw error;
    }
  }

  async updateProfile(userId, updates) {
    try {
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
    } catch (error) {
      console.error('Error updating user profile:', error);
      throw error;
    }
  }
}

module.exports = new UserProfileService();
```

#### ج) تحديث Chat Handler

**ملف للتعديل:** `services/ai-engine/server.js`

```javascript
// Add at the top
const personalityLoader = require('./core/personality-loader');
const userProfileService = require('./services/user-profile');

// Modify /api/chat endpoint
app.post('/api/chat', async (req, res) => {
  try {
    const { message, user_id } = req.body;
    
    if (!message) {
      return res.status(400).json({ error: 'Message is required' });
    }
    
    // 1. Get or create user profile
    let userProfile = await userProfileService.getProfile(user_id);
    
    // 2. Detect dialect
    const dialect = personalityLoader.detectDialect(message);
    
    // 3. Get system prompt with user context
    const systemPrompt = personalityLoader.getSystemPrompt(userProfile);
    
    // 4. Get relevant knowledge from RAG (if sector specified)
    let ragContext = '';
    if (userProfile?.specialization_sector) {
      // TODO: Implement RAG search with sector filtering
      // const relevantDocs = await ragService.search(message, {
      //   sector: userProfile.specialization_sector,
      //   region: userProfile.specialization_region
      // });
      // ragContext = relevantDocs.map(doc => doc.content).join('\n\n');
    }
    
    // 5. Build messages
    const messages = [
      { role: 'system', content: systemPrompt },
    ];
    
    if (ragContext) {
      messages.push({ 
        role: 'system', 
        content: `Relevant knowledge:\n${ragContext}` 
      });
    }
    
    messages.push({ role: 'user', content: message });
    
    // 6. Call OpenAI
    const response = await openai.chat.completions.create({
      model: OPENAI_MODEL,
      messages: messages,
      temperature: 0.7,
      max_tokens: 1000
    });
    
    const reply = response.choices[0].message.content;
    
    // 7. Update user profile
    if (userProfile) {
      await userProfileService.updateProfile(user_id, {
        conversation_count: (userProfile.conversation_count || 0) + 1,
        last_interaction: new Date()
      });
    }
    
    // 8. Return response
    res.json({
      reply,
      model: OPENAI_MODEL,
      dialect_detected: dialect,
      sector_context: userProfile?.specialization_sector,
      usage: response.usage,
      timestamp: new Date().toISOString()
    });
    
  } catch (error) {
    console.error('Chat error:', error);
    res.status(500).json({ error: error.message });
  }
});

// Add new endpoint for user profile
app.post('/api/user/profile', async (req, res) => {
  try {
    const { user_id, ...profileData } = req.body;
    
    const profile = await userProfileService.createProfile(user_id, profileData);
    
    res.json(profile);
  } catch (error) {
    console.error('Profile creation error:', error);
    res.status(500).json({ error: error.message });
  }
});

app.get('/api/user/profile/:user_id', async (req, res) => {
  try {
    const profile = await userProfileService.getProfile(req.params.user_id);
    
    if (!profile) {
      return res.status(404).json({ error: 'Profile not found' });
    }
    
    res.json(profile);
  } catch (error) {
    console.error('Profile fetch error:', error);
    res.status(500).json({ error: error.message });
  }
});
```

#### د) تحديث package.json

**ملف للتعديل:** `services/ai-engine/package.json`

```json
{
  "dependencies": {
    "express": "^4.18.2",
    "openai": "^4.20.0",
    "pg": "^8.11.3",
    "ioredis": "^5.3.2",
    "js-yaml": "^4.1.0",
    "cors": "^2.8.5",
    "dotenv": "^16.3.1"
  }
}
```

#### ✅ الإجراء:
```bash
cd /Users/s-nexta/Desktop/NAE-2/services/ai-engine

# 1. إنشاء المجلدات
mkdir -p core services

# 2. إنشاء الملفات (استخدم الكود أعلاه)

# 3. تثبيت Dependencies
npm install js-yaml ioredis

# 4. إعادة بناء الحاوية
docker-compose build nae2-ai-engine

# 5. إعادة التشغيل
docker-compose restart nae2-ai-engine
```

---

## 3️⃣ Gateway Service (اختياري)

### الحاوية: `nae2-gateway`

#### تحديث Routes (إذا كان Gateway يتعامل مع User Management)

**ملف للتعديل:** `services/gateway/server.js`

```javascript
// Add proxy for user profile endpoints
app.use('/api/user', createProxyMiddleware({
  target: 'http://nae2-ai-engine:7001',
  changeOrigin: true
}));
```

---

## 4️⃣ Frontend (إذا موجود)

### الحاوية: `nae2-frontend`

#### إضافة Onboarding Component

**ملف جديد:** `services/frontend/components/OnboardingFlow.jsx`

```javascript
import React, { useState } from 'react';

function OnboardingFlow({ onComplete }) {
  const [step, setStep] = useState(1);
  const [formData, setFormData] = useState({
    first_name: '',
    specialization_sector: '',
    specialization_stage: '',
    specialization_region: ''
  });

  const sectors = [
    { value: 'fintech', label: 'Fintech' },
    { value: 'healthtech', label: 'Healthtech' },
    { value: 'ai_ml', label: 'AI/ML' },
    { value: 'saas', label: 'SaaS' },
    { value: 'ecommerce', label: 'E-commerce' },
    { value: 'edtech', label: 'Edtech' }
  ];

  const stages = [
    { value: 'seed', label: 'Seed' },
    { value: 'series_a', label: 'Series A' },
    { value: 'series_b', label: 'Series B' },
    { value: 'growth', label: 'Growth' }
  ];

  const regions = [
    { value: 'uae', label: 'UAE' },
    { value: 'saudi', label: 'Saudi Arabia' },
    { value: 'egypt', label: 'Egypt' },
    { value: 'mena', label: 'MENA (General)' }
  ];

  const handleSubmit = async () => {
    await onComplete(formData);
  };

  return (
    <div className="onboarding-flow">
      <h2>مرحباً! دعنا نخصص تجربتك</h2>
      
      {step === 1 && (
        <div>
          <label>ما اسمك؟</label>
          <input
            value={formData.first_name}
            onChange={(e) => setFormData({...formData, first_name: e.target.value})}
          />
          <button onClick={() => setStep(2)}>التالي</button>
        </div>
      )}
      
      {step === 2 && (
        <div>
          <label>ما هو المجال الذي يهمك؟</label>
          <select
            value={formData.specialization_sector}
            onChange={(e) => setFormData({...formData, specialization_sector: e.target.value})}
          >
            <option value="">اختر...</option>
            {sectors.map(s => <option key={s.value} value={s.value}>{s.label}</option>)}
          </select>
          <button onClick={() => setStep(3)}>التالي</button>
        </div>
      )}
      
      {step === 3 && (
        <div>
          <label>أي مرحلة تركز عليها؟</label>
          <select
            value={formData.specialization_stage}
            onChange={(e) => setFormData({...formData, specialization_stage: e.target.value})}
          >
            <option value="">اختر...</option>
            {stages.map(s => <option key={s.value} value={s.value}>{s.label}</option>)}
          </select>
          <button onClick={() => setStep(4)}>التالي</button>
        </div>
      )}
      
      {step === 4 && (
        <div>
          <label>أي منطقة جغرافية؟</label>
          <select
            value={formData.specialization_region}
            onChange={(e) => setFormData({...formData, specialization_region: e.target.value})}
          >
            <option value="">اختر...</option>
            {regions.map(r => <option key={r.value} value={r.value}>{r.label}</option>)}
          </select>
          <button onClick={handleSubmit}>ابدأ</button>
        </div>
      )}
    </div>
  );
}

export default OnboardingFlow;
```

---

## 5️⃣ Environment Variables

### ملف للتعديل: `.env`

```bash
# Add these variables
PERSONALITY_PACK=vc-advisor
ENABLE_USER_PROFILES=true
ENABLE_MARKET_INTELLIGENCE=true
```

---

## 6️⃣ Docker Compose (اختياري)

### ملف للتعديل: `docker-compose.yml`

```yaml
services:
  nae2-ai-engine:
    # ... existing config
    volumes:
      - ./services/ai-engine:/app
      - ./specialization-packs:/specialization-packs:ro  # Add this
    environment:
      - PERSONALITY_PACK=${PERSONALITY_PACK:-vc-advisor}
```

---

## 📋 ملخص الملفات المطلوب تعديلها

### ✅ ملفات جديدة (إنشاء):
```
1. database/init/08_user_profiles.sql
2. database/init/09_documents_metadata.sql
3. services/ai-engine/core/personality-loader.js
4. services/ai-engine/services/user-profile.js
5. services/frontend/components/OnboardingFlow.jsx (إذا موجود frontend)
```

### ✅ ملفات للتعديل:
```
1. services/ai-engine/server.js
2. services/ai-engine/package.json
3. .env
4. docker-compose.yml (اختياري)
5. services/gateway/server.js (اختياري)
```

### ✅ ملفات موجودة (لا تحتاج تعديل):
```
1. specialization-packs/vc-advisor/personality-enhanced.yaml ✓
2. specialization-packs/vc-advisor/market-intelligence.yaml ✓
3. specialization-packs/vc-advisor/prompts/system-prompt-enhanced.txt ✓
4. specialization-packs/vc-advisor/README.md ✓
```

---

## 🚀 خطوات التطبيق السريعة

```bash
# 1. Database
docker exec nae2-postgres psql -U nexta -d nexta_main -f /docker-entrypoint-initdb.d/08_user_profiles.sql
docker exec nae2-postgres psql -U nexta -d nexta_main -f /docker-entrypoint-initdb.d/09_documents_metadata.sql

# 2. AI Engine
cd /Users/s-nexta/Desktop/NAE-2/services/ai-engine
npm install js-yaml ioredis
# (أضف الملفات الجديدة)
docker-compose build nae2-ai-engine
docker-compose restart nae2-ai-engine

# 3. Test
curl -X POST http://localhost:7001/api/chat \
  -H "Content-Type: application/json" \
  -d '{"message": "مرحباً", "user_id": "test-123"}'

# 4. Verify
docker logs nae2-ai-engine | grep "Personality configurations loaded"
```

---

## ✅ Checklist النهائي

- [ ] إنشاء جدول user_profiles
- [ ] تحديث جدول documents بـ metadata
- [ ] إضافة personality-loader.js
- [ ] إضافة user-profile.js
- [ ] تحديث server.js في AI Engine
- [ ] تحديث package.json
- [ ] تثبيت dependencies الجديدة
- [ ] إعادة بناء nae2-ai-engine
- [ ] اختبار API endpoints
- [ ] التحقق من logs

**بعد هذه الخطوات، النظام سيعمل بكفاءة مع التخصص الكامل!** 🚀

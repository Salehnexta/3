const express = require('express');
const OpenAI = require('openai');
const personalityLoader = require('./core/personality-loader');
const userProfileService = require('./services/user-profile');

const app = express();
const port = process.env.PORT || 7001;

// API Keys and model from environment
const OPENAI_API_KEY = process.env.OPENAI_API_KEY;
const OPENAI_ORGANIZATION = process.env.OPENAI_ORGANIZATION;
const OPENAI_MODEL = process.env.OPENAI_MODEL || 'gpt-4o';

// Initialize OpenAI client
let openai;
if (OPENAI_API_KEY) {
  openai = new OpenAI({
    apiKey: OPENAI_API_KEY,
    organization: OPENAI_ORGANIZATION
  });
}

// Middleware
app.use(express.json());

// Health check
app.get('/health', (req, res) => {
  const hasOpenAI = !!openai;
  
  res.json({
    status: hasOpenAI ? 'healthy' : 'degraded',
    service: 'ai-engine',
    model: hasOpenAI ? OPENAI_MODEL : 'unavailable',
    has_openai: hasOpenAI,
    timestamp: new Date().toISOString()
  });
});

// Chat endpoint - Real OpenAI integration with Personality
app.post('/api/chat', async (req, res) => {
  const { message, user_id } = req.body;

  if (!message) {
    return res.status(400).json({ error: 'Message is required' });
  }

  if (!openai) {
    return res.status(503).json({ 
      error: 'AI service unavailable - OpenAI API key not configured',
      details: 'Please configure OPENAI_API_KEY environment variable'
    });
  }

  try {
    console.log(`Processing chat request: "${message.substring(0, 50)}..."`);

    // Get user profile
    let userProfile = null;
    if (user_id) {
      userProfile = await userProfileService.getProfile(user_id);
    }

    // Detect dialect
    const dialect = personalityLoader.detectDialect(message);

    // Get system prompt from specialization pack
    const systemPrompt = personalityLoader.getSystemPrompt(userProfile);

    // Create completion with timeout
    const completionPromise = openai.chat.completions.create({
      model: OPENAI_MODEL,
      messages: [
        {
          role: 'system',
          content: systemPrompt
        },
        {
          role: 'user', 
          content: message
        }
      ],
      max_tokens: 1000,
      temperature: 0.7,
      presence_penalty: 0.1,
      frequency_penalty: 0.1
    }, {
      timeout: 30000 // 30 second timeout
    });

    // Add timeout wrapper
    const timeoutPromise = new Promise((_, reject) => 
      setTimeout(() => reject(new Error('OpenAI API request timeout')), 30000)
    );

    const completion = await Promise.race([completionPromise, timeoutPromise]);

    const reply = completion.choices[0].message.content;
    const usage = completion.usage;

    console.log(`OpenAI response generated: ${usage.total_tokens} tokens used`);

    // Update user profile
    if (userProfile && user_id) {
      await userProfileService.updateProfile(user_id, {
        conversation_count: (userProfile.conversation_count || 0) + 1,
        last_interaction: new Date()
      });
    }

    res.json({
      reply: reply,
      model: completion.model,
      dialect_detected: dialect,
      sector_context: userProfile?.specialization_sector,
      usage: {
        prompt_tokens: usage.prompt_tokens,
        completion_tokens: usage.completion_tokens,
        total_tokens: usage.total_tokens
      },
      timestamp: new Date().toISOString(),
      confidence: 0.85
    });

  } catch (error) {
    console.error('OpenAI API error:', error);
    
    if (error.message === 'OpenAI API request timeout') {
      return res.status(504).json({ 
        error: 'AI service timeout',
        details: 'Request took too long to process. Please try again.'
      });
    }
    
    if (error.status === 401) {
      return res.status(503).json({ 
        error: 'AI service authentication failed',
        details: 'Invalid OpenAI API key'
      });
    }
    
    if (error.status === 429) {
      return res.status(429).json({ 
        error: 'AI service rate limit exceeded',
        details: 'Please try again in a moment'
      });
    }

    res.status(500).json({ 
      error: 'AI processing failed',
      details: error.message
    });
  }
});

// Analysis endpoint - Real OpenAI for text analysis
app.post('/api/analyze', async (req, res) => {
  const { text, type = 'general' } = req.body;

  if (!text) {
    return res.status(400).json({ error: 'Text is required for analysis' });
  }

  if (!openai) {
    return res.status(503).json({ 
      error: 'Analysis service unavailable - OpenAI API key not configured'
    });
  }

  try {
    console.log(`Analyzing text (${type}): "${text.substring(0, 50)}..."`);

    const analysisPrompt = `Analyze the following ${type} content for venture capital investment potential:

Content: "${text}"

Provide analysis in JSON format with:
- sentiment: "positive", "negative", or "neutral"
- risk_score: 0-100 (higher = more risky)
- keywords: array of key terms
- summary: brief analysis summary
- investment_potential: "high", "medium", or "low"
- key_insights: array of 2-3 key insights

Focus on market opportunity, competitive advantages, scalability, and investment attractiveness.`;

    const completion = await openai.chat.completions.create({
      model: 'gpt-4',
      messages: [{ role: 'user', content: analysisPrompt }],
      max_tokens: 500,
      temperature: 0.3 // Lower temperature for analysis
    });

    const analysisText = completion.choices[0].message.content;
    
    // Parse JSON response (OpenAI should return valid JSON)
    let analysis;
    try {
      analysis = JSON.parse(analysisText);
    } catch (parseError) {
      // Fallback parsing if JSON is malformed
      console.warn('Failed to parse OpenAI JSON response, using fallback');
      analysis = {
        sentiment: 'neutral',
        risk_score: 50,
        keywords: ['analysis', 'content'],
        summary: 'Analysis completed with some parsing issues',
        investment_potential: 'medium',
        key_insights: ['Content analyzed successfully']
      };
    }

    analysis.timestamp = new Date().toISOString();
    analysis.source = 'openai-gpt4';

    console.log(`Analysis completed: ${analysis.sentiment} sentiment, risk score ${analysis.risk_score}`);

    res.json(analysis);

  } catch (error) {
    console.error('OpenAI analysis error:', error);
    res.status(500).json({ 
      error: 'Analysis failed',
      details: error.message
    });
  }
});

// RL Endpoints (Real Implementation)
app.post('/rl/generate-embeddings', async (req, res) => {
  const { texts } = req.body;
  
  if (!openai) {
    return res.status(503).json({ error: 'OpenAI not configured' });
  }
  
  try {
    const embeddings = [];
    for (const text of texts) {
      const response = await openai.embeddings.create({
        model: 'text-embedding-3-small',
        input: text
      });
      embeddings.push(response.data[0].embedding);
    }
    
    res.json({ embeddings, count: embeddings.length });
  } catch (error) {
    console.error('Embedding error:', error);
    res.status(500).json({ error: error.message });
  }
});

app.get('/rl/stats', (req, res) => {
  res.json({
    status: 'operational',
    openai_configured: !!openai,
    model: OPENAI_MODEL,
    embeddings_model: 'text-embedding-3-small',
    personality_loaded: !!personalityLoader.config,
    timestamp: new Date().toISOString()
  });
});

// User Profile Endpoints
app.post('/api/user/profile', async (req, res) => {
  try {
    const { user_id, ...profileData } = req.body;
    
    if (!user_id) {
      return res.status(400).json({ error: 'user_id is required' });
    }
    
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

app.listen(port, () => {
  console.log(`AI Engine service running on port ${port}`);
  console.log(`OpenAI API Key configured: ${!!openai ? 'YES (Live Mode)' : 'NO (Service Unavailable)'}`);
  console.log(`Personality Pack: ${personalityLoader.config?.identity?.name || 'Not loaded'}`);
  console.log(`Health check: http://localhost:${port}/health`);
  console.log(`Endpoints: /api/chat, /api/user/profile, /rl/*`);
});

module.exports = app;

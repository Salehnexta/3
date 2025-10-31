const request = require('supertest');
const nock = require('nock');

describe('AI Engine API Integration Tests', () => {
  let app;
  let redis;

  beforeAll(async () => {
    // Import the app
    app = require('../server');

    // Mock Redis for testing
    redis = {
      get: jest.fn(),
      setex: jest.fn(),
      ping: jest.fn().mockResolvedValue('PONG')
    };
    global.redis = redis;
  });

  afterEach(() => {
    jest.clearAllMocks();
    nock.cleanAll();
  });

  describe('POST /api/chat', () => {
    test('validates input correctly', async () => {
      const response = await request(app)
        .post('/api/chat')
        .send({ message: '<script>alert("xss")</script>' });

      expect(response.status).toBe(400);
      expect(response.body.error).toBe('Invalid input');
      expect(response.body.details[0].msg).toContain('invalid characters');
    });

    test('requires message field', async () => {
      const response = await request(app)
        .post('/api/chat')
        .send({});

      expect(response.status).toBe(400);
      expect(response.body.error).toBe('Message is required');
    });

    test('returns cached response when available', async () => {
      const cachedResponse = {
        reply: 'Cached response',
        model: 'gpt-4',
        cached: true
      };

      redis.get.mockResolvedValue(JSON.stringify(cachedResponse));

      const response = await request(app)
        .post('/api/chat')
        .send({ message: 'test message' });

      expect(response.status).toBe(200);
      expect(response.body).toEqual(cachedResponse);
    });

    test('handles OpenAI API errors gracefully', async () => {
      // Mock OpenAI API failure
      nock('https://api.openai.com')
        .post('/v1/chat/completions')
        .reply(429, { error: { message: 'Rate limit exceeded' } });

      const response = await request(app)
        .post('/api/chat')
        .send({ message: 'test message' });

      expect(response.status).toBe(429);
      expect(response.body.error).toContain('rate limit');
    });
  });

  describe('POST /api/analyze', () => {
    test('validates analysis input', async () => {
      const response = await request(app)
        .post('/api/analyze')
        .send({ text: '' });

      expect(response.status).toBe(400);
      expect(response.body.error).toBe('Text is required for analysis');
    });

    test('accepts valid analysis request', async () => {
      nock('https://api.openai.com')
        .post('/v1/chat/completions')
        .reply(200, {
          choices: [{
            message: { content: '{"sentiment":"positive","risk_score":30,"keywords":["growth"],"summary":"Good potential","investment_potential":"high","key_insights":["Strong market position"]}' }
          }],
          usage: { prompt_tokens: 100, completion_tokens: 50, total_tokens: 150 },
          model: 'gpt-4'
        });

      const response = await request(app)
        .post('/api/analyze')
        .send({ text: 'This startup has great potential', type: 'startup' });

      expect(response.status).toBe(200);
      expect(response.body.sentiment).toBe('positive');
      expect(response.body.cost).toBeDefined();
    });
  });

  describe('GET /health', () => {
    test('returns health status', async () => {
      const response = await request(app)
        .get('/health');

      expect(response.status).toBe(200);
      expect(response.body.status).toMatch(/healthy|degraded/);
      expect(response.body.service).toBe('ai-engine');
    });
  });

  describe('Rate Limiting', () => {
    test('enforces chat rate limits', async () => {
      // Make multiple requests quickly
      const promises = [];
      for (let i = 0; i < 15; i++) {
        promises.push(
          request(app)
            .post('/api/chat')
            .send({ message: `test message ${i}` })
        );
      }

      const responses = await Promise.all(promises);
      const rateLimitedResponses = responses.filter(r => r.status === 429);

      // Should have some rate limited responses
      expect(rateLimitedResponses.length).toBeGreaterThan(0);
    });
  });

  describe('A/B Testing', () => {
    test('assigns variants consistently', async () => {
      const userId = 'test-user-123';

      // Make multiple requests with same user ID
      const responses = [];
      for (let i = 0; i < 3; i++) {
        const response = await request(app)
          .post('/api/chat')
          .set('X-User-ID', userId)
          .send({ message: 'consistency test' });
        responses.push(response);
      }

      // All responses should have the same variant for the same user
      const variants = responses.map(r => r.body.variant).filter(Boolean);
      if (variants.length > 1) {
        const firstVariant = variants[0];
        variants.forEach(variant => {
          expect(variant).toBe(firstVariant);
        });
      }
    });
  });
});

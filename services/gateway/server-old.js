const express = require('express');
const { createProxyMiddleware } = require('http-proxy-middleware');
const cors = require('cors');

const app = express();
const PORT = process.env.PORT || 80;

// Middleware
app.use(cors());
app.use(express.json());

// Health check endpoint
app.get('/health', (req, res) => {
  res.json({
    status: 'healthy',
    service: 'nae2-gateway',
    timestamp: new Date().toISOString(),
    version: '1.0.0'
  });
});

// Readiness check
app.get('/ready', (req, res) => {
  // Check if backend services are available
  const services = ['ai-engine', 'model-router', 'learning-hub', 'connectors'];
  const checks = services.map(service => {
    return new Promise((resolve) => {
      // For now, assume services are ready (implement real checks later)
      setTimeout(() => resolve({ service, status: 'ready' }), 100);
    });
  });

  Promise.all(checks).then(results => {
    res.json({
      status: 'ready',
      services: results,
      timestamp: new Date().toISOString()
    });
  });
});

// API Routes - proxy to backend services
// AI Engine routes
app.use('/api/ai', createProxyMiddleware({
  target: 'http://nae2-ai-engine:7001',
  changeOrigin: true,
  pathRewrite: { '^/api/ai': '/api' },
  onError: (err, req, res) => {
    console.error('AI Engine proxy error:', err.message);
    res.status(503).json({ error: 'AI Engine service unavailable' });
  }
}));

// Model Router routes
app.use('/api/models', createProxyMiddleware({
  target: 'http://nae2-model-router:7007',
  changeOrigin: true,
  pathRewrite: { '^/api/models': '/api' },
  onError: (err, req, res) => {
    console.error('Model Router proxy error:', err.message);
    res.status(503).json({ error: 'Model Router service unavailable' });
  }
}));

// Learning Hub routes
app.use('/api/learning', createProxyMiddleware({
  target: 'http://learning-hub:7005',
  changeOrigin: true,
  pathRewrite: { '^/api/learning': '/api' },
  onError: (err, req, res) => {
    console.error('Learning Hub proxy error:', err.message);
    res.status(503).json({ error: 'Learning Hub service unavailable' });
  }
}));

// Orchestrator routes
app.use('/api/orchestrate', createProxyMiddleware({
  target: 'http://nae2-langgraph-orchestrator:7003',
  changeOrigin: true,
  pathRewrite: { '^/api/orchestrate': '/api' },
  onError: (err, req, res) => {
    console.error('Orchestrator proxy error:', err.message);
    res.status(503).json({ error: 'Orchestrator service unavailable' });
  }
}));

// RAG Learner routes
app.use('/api/rag', createProxyMiddleware({
  target: 'http://nae2-rag-learner:7004',
  changeOrigin: true,
  pathRewrite: { '^/api/rag': '/api' },
  onError: (err, req, res) => {
    console.error('RAG Learner proxy error:', err.message);
    res.status(503).json({ error: 'RAG Learner service unavailable' });
  }
}));

// Connectors routes
app.use('/api/connectors', createProxyMiddleware({
  target: 'http://nae2-connectors:7008',
  changeOrigin: true,
  pathRewrite: { '^/api/connectors': '/api' },
  onError: (err, req, res) => {
    console.error('Connectors proxy error:', err.message);
    res.status(503).json({ error: 'Connectors service unavailable' });
  }
}));

// Specialization Pack routes
app.use('/api/specialization', createProxyMiddleware({
  target: 'http://nae2-specialization-pack:7009',
  changeOrigin: true,
  pathRewrite: { '^/api/specialization': '/api' },
  onError: (err, req, res) => {
    console.error('Specialization Pack proxy error:', err.message);
    res.status(503).json({ error: 'Specialization Pack service unavailable' });
  }
}));

// Chat endpoint - route to AI Engine for now (implement real routing later)
app.use('/api/chat', createProxyMiddleware({
  target: 'http://nae2-ai-engine:7001',
  changeOrigin: true,
  timeout: 120000, // 120 seconds for OpenAI API calls
  proxyTimeout: 120000,
  onError: (err, req, res) => {
    console.error('Chat proxy error:', err.message);
    // Fallback response if AI Engine is unavailable
    if (!res.headersSent) {
      res.status(503).json({
        error: "AI service unavailable",
        details: err.message,
        fallback: true,
        timestamp: new Date().toISOString()
      });
    }
  }
}));

// Catch-all for unknown routes
app.use('*', (req, res) => {
  res.status(404).json({ error: 'API endpoint not found' });
});

// Error handling middleware
app.use((err, req, res, next) => {
  console.error('Gateway error:', err);
  res.status(500).json({ error: 'Internal server error' });
});

app.listen(PORT, () => {
  console.log(`NAE-2 API Gateway running on port ${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/health`);
  console.log('Proxy routes configured for all backend services');
});

module.exports = app;

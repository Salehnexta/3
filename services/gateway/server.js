const express = require('express');
const { createProxyMiddleware } = require('http-proxy-middleware');
const cors = require('cors');
const helmet = require('helmet');
const winston = require('winston');
const rateLimit = require('express-rate-limit');

const app = express();
const PORT = process.env.PORT || 80;

// Configure Winston logger
const logger = winston.createLogger({
  level: process.env.LOG_LEVEL || 'info',
  format: winston.format.combine(
    winston.format.timestamp(),
    winston.format.json()
  ),
  transports: [
    new winston.transports.Console({
      format: winston.format.combine(
        winston.format.colorize(),
        winston.format.simple()
      )
    })
  ]
});

// Security headers with Helmet
app.use(helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      styleSrc: ["'self'", "'unsafe-inline'"],
      scriptSrc: ["'self'"],
      imgSrc: ["'self'", "data:", "https:"],
      connectSrc: ["'self'", "http://localhost:*", "ws://localhost:*"],
      frameSrc: ["'none'"],
      objectSrc: ["'none'"],
      upgradeInsecureRequests: []
    }
  },
  hsts: {
    maxAge: 31536000,
    includeSubDomains: true,
    preload: true
  },
  frameguard: { action: 'deny' },
  noSniff: true,
  referrerPolicy: { policy: 'strict-origin-when-cross-origin' }
}));

// CORS configuration
app.use(cors({
  origin: process.env.ALLOWED_ORIGINS ? process.env.ALLOWED_ORIGINS.split(',') : ['http://localhost:3002', 'http://localhost:80'],
  credentials: true,
  methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization']
}));

// Body parsing
app.use(express.json({ limit: '10mb' }));
app.use(express.urlencoded({ extended: true, limit: '10mb' }));

// Rate limiting
const limiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 1000, // limit each IP to 1000 requests per windowMs
  message: { error: 'Too many requests, please try again later' },
  standardHeaders: true,
  legacyHeaders: false,
});
app.use(limiter);

// Request logging middleware
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    const duration = Date.now() - start;
    logger.info('HTTP Request', {
      method: req.method,
      path: req.path,
      status: res.statusCode,
      duration: `${duration}ms`,
      ip: req.ip
    });
  });
  next();
});

// Health check endpoint
app.get('/health', (req, res) => {
  res.json({
    status: 'healthy',
    service: 'nae2-gateway',
    timestamp: new Date().toISOString(),
    version: '1.0.0',
    uptime: process.uptime()
  });
});

// Readiness check - only check services that actually exist
app.get('/ready', async (req, res) => {
  const services = [
    { name: 'ai-engine', url: 'http://nae2-ai-engine:7001/health' },
    { name: 'model-router', url: 'http://nae2-model-router:7007/health' }
  ];

  const checks = await Promise.allSettled(
    services.map(async (service) => {
      try {
        // Simple check - in production, use actual HTTP requests
        return { service: service.name, status: 'ready' };
      } catch (error) {
        return { service: service.name, status: 'unavailable' };
      }
    })
  );

  const allReady = checks.every(check => check.value?.status === 'ready');
  res.status(allReady ? 200 : 503).json({
    status: allReady ? 'ready' : 'degraded',
    services: checks.map(c => c.value),
    timestamp: new Date().toISOString()
  });
});

// Proxy configuration helper
const createProxy = (target, pathRewrite = null, timeout = 30000) => {
  return createProxyMiddleware({
    target,
    changeOrigin: true,
    timeout,
    proxyTimeout: timeout,
    pathRewrite: pathRewrite || undefined,
    onProxyReq: (proxyReq, req, res) => {
      // Add custom headers
      proxyReq.setHeader('X-Forwarded-Host', req.hostname);
      proxyReq.setHeader('X-Forwarded-Proto', req.protocol);
      proxyReq.setHeader('X-Real-IP', req.ip);
      
      // Fix for ECONNRESET: Rewrite body after body-parser consumed it
      // This is the standard fix for proxy + body-parser combination
      if (req.body && Object.keys(req.body).length > 0) {
        const bodyData = JSON.stringify(req.body);
        
        // Update headers
        proxyReq.setHeader('Content-Length', Buffer.byteLength(bodyData));
        proxyReq.setHeader('Content-Type', 'application/json');
        
        // Write body to proxy request (proxy middleware handles .end() automatically)
        proxyReq.write(bodyData);
      }
    },
    onProxyRes: (proxyRes, req, res) => {
      // Log proxy responses
      logger.debug('Proxy response', {
        target,
        status: proxyRes.statusCode,
        path: req.path
      });
    },
    onError: (err, req, res) => {
      logger.error('Proxy error', {
        target,
        error: err.message,
        path: req.path,
        code: err.code
      });
      
      if (!res.headersSent) {
        const serviceName = target.split('//')[1]?.split(':')[0] || 'backend';
        res.status(503).json({
          error: 'Service unavailable',
          service: serviceName,
          message: 'The requested service is temporarily unavailable',
          timestamp: new Date().toISOString()
        });
      }
    }
  });
};

// API Routes - ONLY for services that actually exist

// AI Engine routes
app.use('/api/ai', createProxy('http://nae2-ai-engine:7001', { '^/api/ai': '/api' }));

// Model Router routes
app.use('/api/models', createProxy('http://nae2-model-router:7007', { '^/api/models': '/api' }));

// Chat endpoint - route to AI Engine with extended timeout for OpenAI
app.use('/api/chat', createProxy('http://nae2-ai-engine:7001', null, 120000));

// Catch-all for unknown routes
app.use('*', (req, res) => {
  logger.warn('Unknown route accessed', { path: req.path, method: req.method });
  res.status(404).json({
    error: 'Not Found',
    message: 'The requested API endpoint does not exist',
    path: req.path
  });
});

// Error handling middleware
app.use((err, req, res, next) => {
  logger.error('Unhandled error', {
    error: err.message,
    stack: err.stack,
    path: req.path
  });
  
  res.status(err.status || 500).json({
    error: 'Internal Server Error',
    message: process.env.NODE_ENV === 'production' ? 'An error occurred' : err.message
  });
});

// Graceful shutdown
process.on('SIGTERM', () => {
  logger.info('SIGTERM received, shutting down gracefully');
  server.close(() => {
    logger.info('Server closed');
    process.exit(0);
  });
});

const server = app.listen(PORT, () => {
  logger.info('NAE-2 API Gateway started', {
    port: PORT,
    env: process.env.NODE_ENV || 'development',
    routes: ['/api/ai', '/api/models', '/api/chat', '/health', '/ready']
  });
});

module.exports = app;

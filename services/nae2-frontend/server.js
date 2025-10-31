const express = require('express');
const cors = require('cors');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const fs = require('fs');
const path = require('path');
const axios = require('axios');
const rateLimit = require('express-rate-limit');
const Joi = require('joi');
const logger = require('./lib/logger');
const { swaggerUi, serve, setup } = require('./lib/swagger');

const app = express();

// Environment configuration
const PORT = process.env.PORT || 8080;
const GATEWAY_URL = process.env.GATEWAY_URL || 'http://nae2-gateway:80';
const NODE_ENV = process.env.NODE_ENV || 'production';
const JWT_SECRET = process.env.JWT_SECRET;
if (!JWT_SECRET) {
  logger.error('JWT_SECRET environment variable is required');
  process.exit(1);
}
const AI_ENGINE_URL = process.env.AI_ENGINE_URL || 'http://nae2-ai-engine:7001';

// Validation schemas
const registerSchema = Joi.object({
  username: Joi.string().min(3).max(30).required(),
  email: Joi.string().email().allow(''),
  password: Joi.string().min(6).max(100).required()
});

const loginSchema = Joi.object({
  username: Joi.string().required(),
  password: Joi.string().required()
});

const chatSchema = Joi.object({
  message: Joi.string().min(1).max(2000).required(),
  user_id: Joi.string().required(),
  conversation_id: Joi.string().allow(null, '').optional(),
  stream: Joi.boolean().optional()
});

// Rate limiting
const limiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 100, // limit each IP to 100 requests per windowMs
  message: 'Too many requests from this IP, please try again later.',
  standardHeaders: true,
  legacyHeaders: false,
});

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 minutes
  max: 5, // limit each IP to 5 auth requests per windowMs
  message: 'Too many authentication attempts, please try again later.',
  standardHeaders: true,
  legacyHeaders: false,
});

// Middleware
app.use(express.json({ limit: '10mb' }));
app.use(express.static('public'));
app.use(limiter); // Apply general rate limiting

// Security headers middleware
app.use((req, res, next) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('X-XSS-Protection', '1; mode=block');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('Content-Security-Policy', "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'");
  next();
});

// CORS configuration
app.use(cors({
  origin: process.env.CORS_ORIGIN || '*',
  methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization', 'X-Request-Id', 'X-Correlation-Id'],
  credentials: true
}));

// Health check endpoint
app.get('/health', (req, res) => {
  res.json({ 
    status: 'healthy',
    service: 'nae2-frontend', 
    timestamp: new Date().toISOString(),
    uptime: process.uptime(),
    version: require('./package.json').version,
    environment: NODE_ENV
  });
});

// Readiness check endpoint
app.get('/ready', async (req, res) => {
  try {
    const axios = require('axios');
    await axios.get(`${GATEWAY_URL}/health`, { timeout: 5000 });
    res.json({ ready: true, gateway: 'reachable' });
  } catch (error) {
    res.status(503).json({ ready: false, gateway: 'unreachable', error: error.message });
  }
});

// Serve dashboard as root page
app.get('/', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'dashboard.html'));
});

// Serve login page
app.get('/login', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'login.html'));
});

// Serve register page
app.get('/register', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'register.html'));
});

// User storage
const USERS_FILE = path.join(__dirname, 'users.json');
let users = [];
try {
  if (fs.existsSync(USERS_FILE)) {
    users = JSON.parse(fs.readFileSync(USERS_FILE, 'utf8'));
  }
} catch (error) {
  console.error('Error loading users:', error);
}

function saveUsers() {
  try {
    fs.writeFileSync(USERS_FILE, JSON.stringify(users, null, 2));
  } catch (error) {
    console.error('Error saving users:', error);
  }
}

// Register
app.post('/api/register', authLimiter, async (req, res) => {
  // Validate input
  const { error, value } = registerSchema.validate(req.body);
  if (error) {
    return res.status(400).json({ error: error.details[0].message });
  }

  const { username, email, password } = value;

  if (users.find(u => u.username === username)) {
    return res.status(409).json({ error: 'Username already exists' });
  }

  const hashedPassword = await bcrypt.hash(password, 10);
  const newUser = {
    id: Date.now(),
    username,
    email: email || '',
    password: hashedPassword,
    createdAt: new Date().toISOString()
  };

  users.push(newUser);
  saveUsers();

  const token = jwt.sign({ id: newUser.id, username: newUser.username }, JWT_SECRET, { expiresIn: '24h' });

  res.json({
    token,
    user: {
      id: newUser.id,
      username: newUser.username,
      email: newUser.email
    },
    message: 'User registered successfully'
  });
});

// Login
app.post('/api/login', authLimiter, async (req, res) => {
  // Validate input
  const { error, value } = loginSchema.validate(req.body);
  if (error) {
    return res.status(400).json({ error: error.details[0].message });
  }

  const { username, password } = value;

  const user = users.find(u => u.username === username);
  if (!user) {
    return res.status(401).json({ error: 'Invalid credentials' });
  }

  const validPassword = await bcrypt.compare(password, user.password);
  if (!validPassword) {
    return res.status(401).json({ error: 'Invalid credentials' });
  }

  const token = jwt.sign({ id: user.id, username: user.username }, JWT_SECRET, { expiresIn: '24h' });

  res.json({
    token,
    user: {
      id: user.id,
      username: user.username,
      email: user.email
    },
    message: 'Login successful'
  });
});

// Get user info
app.get('/api/me', (req, res) => {
  const token = req.headers.authorization?.replace('Bearer ', '');
  if (!token) {
    return res.status(401).json({ error: 'No token provided' });
  }

  try {
    const decoded = jwt.verify(token, JWT_SECRET);
    const user = users.find(u => u.id === decoded.id);
    if (!user) {
      return res.status(404).json({ error: 'User not found' });
    }

    res.json({
      id: user.id,
      username: user.username,
      email: user.email,
      createdAt: user.createdAt
    });
  } catch (error) {
    res.status(401).json({ error: 'Invalid token' });
  }
});

// Proxy chat requests to AI Engine
app.post('/api/chat', async (req, res) => {
  // Validate input
  const { error, value } = chatSchema.validate(req.body);
  if (error) {
    return res.status(400).json({ error: error.details[0].message });
  }

  try {
    logger.info('Proxying chat request to AI Engine', {
      aiEngineUrl: AI_ENGINE_URL,
      userId: value.user_id,
      messageLength: value.message.length
    });
    const response = await axios.post(`${AI_ENGINE_URL}/api/chat`, value, {
      headers: {
        'Content-Type': 'application/json',
        'Authorization': req.headers.authorization || ''
      },
      timeout: 60000
    });
    
    res.json(response.data);
  } catch (error) {
    logger.error('AI Engine proxy error', {
      error: error.message,
      aiEngineUrl: AI_ENGINE_URL,
      statusCode: error.response?.status,
      responseData: error.response?.data
    });
    if (error.response) {
      res.status(error.response.status).json(error.response.data);
    } else {
      res.status(503).json({ error: 'AI service unavailable', details: error.message });
    }
  }
});

// Proxy analysis requests to AI Engine
app.post('/api/analyze', async (req, res) => {
  try {
    const response = await axios.post(`${AI_ENGINE_URL}/api/analyze`, req.body, {
      headers: {
        'Content-Type': 'application/json',
        'Authorization': req.headers.authorization || ''
      },
      timeout: 60000
    });
    
    res.json(response.data);
  } catch (error) {
    console.error('AI Engine analysis proxy error:', error.message);
    if (error.response) {
      res.status(error.response.status).json(error.response.data);
    } else {
      res.status(503).json({ error: 'Analysis service unavailable', details: error.message });
    }
  }
});

app.listen(PORT, () => {
  console.log(`NEXTA Frontend running on port ${PORT}`);
  console.log(`AI Engine URL: ${AI_ENGINE_URL}`);
  console.log('Serving static files and proxying AI requests');
});

module.exports = app;

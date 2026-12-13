const express = require('express');
const cors = require('cors');
require('dotenv').config();

const aiRoutes = require('./routes/ai.routes');

const app = express();
const PORT = process.env.PORT || 5000;

// Middlewares
app.use(cors());
app.use(express.json({ limit: '25mb' }));
app.use(express.urlencoded({ extended: true, limit: '25mb' }));

// Health Check
app.get('/api/v1/health', (req, res) => {
  res.status(200).json({
    status: 'healthy',
    service: 'Thrifty Backend API',
    version: '1.1.0',
    timestamp: new Date().toISOString()
  });
});

// AI Routes
app.use('/api/v1/ai', aiRoutes);

// Root route
app.get('/', (req, res) => {
  res.send({
    message: 'Welcome to Thrifty Backend API',
    endpoints: {
      health: 'GET /api/v1/health',
      aiHealth: 'GET /api/v1/ai/health',
      aiGrading: 'POST /api/v1/ai/grade-and-classify',
      aiGradingMulti: 'POST /api/v1/ai/grade-and-classify-multi'
    }
  });
});

if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`===============================================`);
    console.log(`  Thrifty Backend running on port ${PORT}`);
    console.log(`  AI Single: http://localhost:${PORT}/api/v1/ai/grade-and-classify`);
    console.log(`  AI Multi : http://localhost:${PORT}/api/v1/ai/grade-and-classify-multi`);
    console.log(`===============================================`);
  });
}

module.exports = app;

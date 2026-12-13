const express = require('express');
const router = express.Router();
const multer = require('multer');
const aiController = require('../controllers/ai.controller');

// In-memory upload buffer for AI processing
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 10 * 1024 * 1024 } // 10MB limit per file
});

/**
 * @route   GET /api/v1/ai/health
 * @desc    Report Express AI proxy and downstream Python ML service status
 * @access  Public
 */
router.get('/health', aiController.getAiHealth);

/**
 * @route   POST /api/v1/ai/grade-and-classify
 * @desc    Analyze single clothing photo for category classification and condition grading (A-D)
 * @access  Public / Authenticated
 */
router.post('/grade-and-classify', upload.single('image'), aiController.gradeAndClassify);

/**
 * @route   POST /api/v1/ai/grade-and-classify-multi
 * @desc    Analyze up to 6 clothing photos of the same item via ensemble/multi-view averaging
 * @access  Public / Authenticated
 */
router.post('/grade-and-classify-multi', upload.array('images', 6), aiController.gradeAndClassifyMulti);

module.exports = router;

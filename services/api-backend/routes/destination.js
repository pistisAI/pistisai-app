/**
 * Destination Routes
 *
 * Provides REST API endpoints for managing backup destinations.
 */

import express from 'express';
import logger from '../logger.js';
import { getDestinationService } from '../services/destination-service.js';
import { authenticateJWT, requireAdmin } from '../middleware/auth.js';

const router = express.Router();
const destinationService = getDestinationService();

/**
 * GET /destination/all
 * List all configured destinations
 * Admin only
 */
router.get('/destination/all', authenticateJWT, requireAdmin, async (req, res) => {
  try {
    const destinations = await destinationService.listDestinations();
    res.status(200).json({
      success: true,
      destinations,
      count: destinations.length,
    });
  } catch (error) {
    logger.error('🔴 [DestinationRoutes] Failed to list destinations', {
      error: error.message,
    });

    res.status(500).json({
      success: false,
      error: 'Failed to list destinations',
    });
  }
});

/**
 * POST /destination/:destinationId/restore/:backupId
 * Restore a backup file from a destination
 * Admin only
 */
router.post(
  '/destination/:destinationId/restore/:backupId',
  authenticateJWT,
  requireAdmin,
  async (req, res) => {
    const { destinationId, backupId } = req.params;
    const { backupFileName } = req.body;

    if (!backupFileName) {
      return res.status(400).json({
        success: false,
        error: 'backupFileName is required',
      });
    }

    try {
      logger.info('🔵 [DestinationRoutes] Restoring backup from destination', {
        destinationId,
        backupId,
      });

      const restoredFilePath = await destinationService.restoreFromDestination(
        destinationId,
        backupId,
        backupFileName,
      );

      logger.info('✅ [DestinationRoutes] Backup restored from destination', {
        destinationId,
        backupId,
        restoredFilePath,
      });

      res.status(200).json({
        success: true,
        restoredFilePath,
        message: 'Backup restored successfully',
      });
    } catch (error) {
      logger.error('🔴 [DestinationRoutes] Failed to restore backup from destination', {
        destinationId,
        backupId,
        error: error.message,
      });

      res.status(500).json({
        success: false,
        error: 'Failed to restore backup from destination',
        message: error.message,
      });
    }
  },
);

export default router;

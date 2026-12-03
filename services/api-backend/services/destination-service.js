/**
 * Destination Service
 *
 * Handles backup destinations that survive the host, providing off-host storage
 * for critical backup files. Integrates with cloud storage providers and 
 * network file systems.
 */

import fs from 'fs';
import path from 'path';
import { execFile } from 'child_process';
import { promisify } from 'util';
import logger from '../logger.js';

const execFileAsync = promisify(execFile);

export class DestinationService {
  constructor(options = {}) {
    this.destinations = options.destinations || [];
    this.enabled = options.enabled !== false;
  }

  /**
   * List all configured destinations
   * @returns {Promise<Array>} Array of destination configurations
   */
  async listDestinations() {
    if (!this.enabled) {
      return [];
    }
    
    try {
      logger.debug('📋 [DestinationService] Listing destinations');
      return this.destinations.map(dest => ({
        id: dest.id,
        type: dest.type,
        name: dest.name,
        enabled: dest.enabled !== false,
      }));
    } catch (error) {
      logger.error('🔴 [DestinationService] Failed to list destinations', {
        error: error.message,
      });
      throw error;
    }
  }

  /**
   * Copy a backup file to all enabled destinations
   * @param {string} backupFilePath - Path to the backup file
   * @param {string} backupId - Backup identifier
   * @returns {Promise<Array>} Results for each destination
   */
  async copyToDestinations(backupFilePath, backupId) {
    if (!this.enabled || this.destinations.length === 0) {
      logger.debug('⏭️ [DestinationService] No destinations configured, skipping copy');
      return [];
    }

    const results = [];
    
    for (const dest of this.destinations) {
      if (dest.enabled === false) {
        continue;
      }
      
      try {
        logger.info('🔵 [DestinationService] Copying backup to destination', {
          backupId,
          destination: dest.name,
          type: dest.type,
        });
        
        let result;
        switch (dest.type) {
          case 's3':
            result = await this._copyToS3(backupFilePath, dest, backupId);
            break;
          case 'scp':
            result = await this._copyViaSCP(backupFilePath, dest, backupId);
            break;
          default:
            throw new Error(`Unsupported destination type: ${dest.type}`);
        }
        
        results.push({
          destinationId: dest.id,
          destinationName: dest.name,
          success: true,
          result,
        });
        
        logger.info('✅ [DestinationService] Backup copied to destination', {
          backupId,
          destination: dest.name,
        });
      } catch (error) {
        logger.error('🔴 [DestinationService] Failed to copy backup to destination', {
          backupId,
          destination: dest.name,
          error: error.message,
        });
        
        results.push({
          destinationId: dest.id,
          destinationName: dest.name,
          success: false,
          error: error.message,
        });
      }
    }
    
    return results;
  }

  /**
   * Copy file to S3 bucket
   * @private
   * @param {string} backupFilePath - Path to the backup file
   * @param {Object} dest - Destination configuration
   * @param {string} backupId - Backup identifier
   * @returns {Promise<Object>} Copy result
   */
  async _copyToS3(backupFilePath, dest, backupId) {
    const fileName = path.basename(backupFilePath);
    const s3Path = `${dest.prefix || ''}${backupId}/${fileName}`;
    
    // Using aws-cli for simplicity; in production, consider using AWS SDK
    const args = [
      's3',
      'cp',
      backupFilePath,
      `s3://${dest.bucket}/${s3Path}`,
      '--region',
      dest.region || 'us-east-1',
    ];
    
    if (dest.endpoint) {
      args.push('--endpoint-url', dest.endpoint);
    }
    
    // Add any additional aws-cli flags
    if (dest.flags) {
      args.push(...dest.flags);
    }
    
    const env = {
      ...process.env,
      AWS_ACCESS_KEY_ID: dest.accessKeyId,
      AWS_SECRET_ACCESS_KEY: dest.secretAccessKey,
    };
    
    const result = await execFileAsync('aws', args, { env });
    return { s3Path, ...result };
  }

  /**
   * Copy file via SCP
   * @private
   * @param {string} backupFilePath - Path to the backup file
   * @param {Object} dest - Destination configuration
   * @param {string} backupId - Backup identifier
   * @returns {Promise<Object>} Copy result
   */
  async _copyViaSCP(backupFilePath, dest, backupId) {
    const fileName = path.basename(backupFilePath);
    const remotePath = `${dest.path}/${backupId}/${fileName}`;
    
    // Ensure remote directory exists
    await execFileAsync('ssh', [
      '-i', dest.privateKey,
      `-p${dest.port || 22}`,
      `${dest.user}@${dest.host}`,
      `mkdir -p "${path.dirname(remotePath)}"`,
    ]);
    
    // Copy file
    const args = [
      '-i', dest.privateKey,
      `-P${dest.port || 22}`,
      backupFilePath,
      `${dest.user}@${dest.host}:${remotePath}`,
    ];
    
    const result = await execFileAsync('scp', args);
    return { remotePath, ...result };
  }

  /**
   * Restore a backup file from a destination
   * @param {string} destinationId - Destination identifier
   * @param {string} backupId - Backup identifier
   * @param {string} backupFileName - Backup file name
   * @returns {Promise<string>} Path to the restored file
   */
  async restoreFromDestination(destinationId, backupId, backupFileName) {
    const dest = this.destinations.find(d => d.id === destinationId);
    if (!dest) {
      throw new Error(`Destination not found: ${destinationId}`);
    }
    
    if (dest.enabled === false) {
      throw new Error(`Destination is disabled: ${dest.name}`);
    }
    
    try {
      logger.info('🔵 [DestinationService] Restoring backup from destination', {
        backupId,
        destination: dest.name,
      });
      
      let restoredFilePath;
      switch (dest.type) {
        case 's3':
          restoredFilePath = await this._restoreFromS3(dest, backupId, backupFileName);
          break;
        case 'scp':
          restoredFilePath = await this._restoreViaSCP(dest, backupId, backupFileName);
          break;
        default:
          throw new Error(`Unsupported destination type: ${dest.type}`);
      }
      
      logger.info('✅ [DestinationService] Backup restored from destination', {
        backupId,
        destination: dest.name,
        restoredFilePath,
      });
      
      return restoredFilePath;
    } catch (error) {
      logger.error('🔴 [DestinationService] Failed to restore backup from destination', {
        backupId,
        destination: dest.name,
        error: error.message,
      });
      throw error;
    }
  }

  /**
   * Restore file from S3 bucket
   * @private
   * @param {Object} dest - Destination configuration
   * @param {string} backupId - Backup identifier
   * @param {string} backupFileName - Backup file name
   * @returns {Promise<string>} Path to the restored file
   */
  async _restoreFromS3(dest, backupId, backupFileName) {
    const s3Path = `${dest.prefix || ''}${backupId}/${backupFileName}`;
    const localPath = path.join('/tmp', backupFileName);
    
    const args = [
      's3',
      'cp',
      `s3://${dest.bucket}/${s3Path}`,
      localPath,
      '--region',
      dest.region || 'us-east-1',
    ];
    
    if (dest.endpoint) {
      args.push('--endpoint-url', dest.endpoint);
    }
    
    const env = {
      ...process.env,
      AWS_ACCESS_KEY_ID: dest.accessKeyId,
      AWS_SECRET_ACCESS_KEY: dest.secretAccessKey,
    };
    
    await execFileAsync('aws', args, { env });
    return localPath;
  }

  /**
   * Restore file via SCP
   * @private
   * @param {Object} dest - Destination configuration
   * @param {string} backupId - Backup identifier
   * @param {string} backupFileName - Backup file name
   * @returns {Promise<string>} Path to the restored file
   */
  async _restoreViaSCP(dest, backupId, backupFileName) {
    const remotePath = `${dest.path}/${backupId}/${backupFileName}`;
    const localPath = path.join('/tmp', backupFileName);
    
    const args = [
      '-i', dest.privateKey,
      `-P${dest.port || 22}`,
      `${dest.user}@${dest.host}:${remotePath}`,
      localPath,
    ];
    
    await execFileAsync('scp', args);
    return localPath;
  }
}

// Create singleton instance
let destinationService = null;

/**
 * Get or create destination service instance
 * @param {Object} options - Service options
 * @returns {DestinationService} Service instance
 */
export function getDestinationService(options = {}) {
  if (!destinationService) {
    destinationService = new DestinationService(options);
  }

  return destinationService;
}

// Export default
export default {
  DestinationService,
  getDestinationService,
};
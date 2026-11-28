/**
 * Self-service account deletion.
 *
 * POST /account/delete lets the signed-in user permanently delete their own
 * account. This is a hard delete: it reuses purgeUserData (every row keyed to
 * the user outside the users foreign keys is deleted or pseudonymized) and
 * then removes the users row, all in one transaction. A person approves the
 * deletion by sending the exact confirmation phrase; nothing is deleted
 * without it.
 *
 * Owner decision: an account with a paid subscription that is still billing
 * cannot be deleted. The request is refused with 409 `subscription_active`
 * and nothing is deleted; the person cancels the plan first.
 *
 * The audit record written for the deletion carries no personal data: no
 * user id, email, IP address or user agent.
 */

import express from 'express';
import rateLimit from 'express-rate-limit';
import { z } from 'zod';
import logger from '../logger.js';
import { authenticateJWT, extractUserId } from '../middleware/auth.js';
import { getPool } from '../database/db-pool.js';
import { purgeUserData } from '../services/user-data-purge.js';
import { validateBody } from './misc-body-schemas.js';

export const ACCOUNT_DELETION_CONFIRMATION = 'DELETE MY ACCOUNT';

export const SUBSCRIPTION_ACTIVE_CODE = 'subscription_active';

// Statuses allowed by the subscriptions table (migration 001) that still
// bill or can still bill the customer: `active`; `trialing` (the plan
// converts to a charge when the trial ends); `past_due`, which also holds
// Stripe `unpaid` (see SubscriptionService._mapSubscriptionStatus), because
// the debt and the Stripe subscription still exist. `canceled` and
// `incomplete` (never paid, or expired) do not block. A subscription already
// set to end at the period end (cancel_at_period_end) will not bill again,
// so it does not block either, and neither does the free tier.
const ACTIVE_PAID_SUBSCRIPTION_SQL = `
  SELECT 1
    FROM subscriptions
   WHERE user_id::text = $1
     AND tier <> 'free'
     AND status IN ('active', 'trialing', 'past_due')
     AND COALESCE(cancel_at_period_end, false) = false
   LIMIT 1`;

export const accountDeletionBody = z.object({
  confirm: z.string().max(100),
});

const router = express.Router();

// Strict limit: deletion is irreversible and the confirmation phrase must not
// be brute-forced from a stolen session.
const accountDeletionLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: 5,
  message: {
    error: 'Too many account deletion attempts',
    message: 'Please try again after an hour',
  },
  standardHeaders: true,
  legacyHeaders: false,
});

/**
 * Resolve the signed-in subject to a users row id. The subject can be the
 * primary Access subject, the users.id, the legacy jwt_id, or an extra
 * subject mapped in user_auth_subjects.
 */
async function findUserId(client, subject) {
  const { rows } = await client.query(
    `SELECT u.id::text AS id
       FROM users u
      WHERE u.access_subject = $1
         OR u.id::text = $1
         OR to_jsonb(u)->>'jwt_id' = $1
         OR EXISTS (
              SELECT 1 FROM user_auth_subjects s
               WHERE s.user_id = u.id AND s.subject = $1
            )
      LIMIT 1`,
    [subject],
  );
  return rows?.[0]?.id ?? null;
}

router.post(
  '/delete',
  accountDeletionLimiter,
  authenticateJWT,
  extractUserId,
  ...validateBody(accountDeletionBody),
  async (req, res) => {
    if (req.body.confirm !== ACCOUNT_DELETION_CONFIRMATION) {
      return res.status(400).json({
        error: 'Confirmation required',
        code: 'CONFIRMATION_REQUIRED',
        message: `Send confirm: "${ACCOUNT_DELETION_CONFIRMATION}" to permanently delete your account`,
      });
    }

    let client;
    try {
      client = await getPool().connect();
    } catch (error) {
      logger.error('[AccountDeletion] Database unavailable', {
        errorCode: error?.code || 'unknown',
      });
      return res.status(503).json({
        error: 'Service unavailable',
        code: 'SERVICE_UNAVAILABLE',
      });
    }

    try {
      await client.query('BEGIN');
      const userId = await findUserId(client, req.userId);
      if (!userId) {
        await client.query('ROLLBACK');
        return res.status(404).json({
          error: 'User not found',
          code: 'USER_NOT_FOUND',
        });
      }

      const paid = await client.query(ACTIVE_PAID_SUBSCRIPTION_SQL, [userId]);
      if (paid.rows?.length) {
        await client.query('ROLLBACK');
        return res.status(409).json({
          error: 'Active subscription',
          code: SUBSCRIPTION_ACTIVE_CODE,
          message:
            'Cancel your paid plan first, then delete your account. Nothing was deleted.',
        });
      }

      await purgeUserData(client, userId);
      await client.query('DELETE FROM users WHERE id::text = $1', [userId]);
      // No user id, IP or user agent: the record only says that a
      // self-service deletion happened.
      await client.query(
        `INSERT INTO audit_logs (action, resource_type, severity)
         VALUES ('account_self_deleted', 'account', 'info')`,
      );
      await client.query('COMMIT');

      logger.info('[AccountDeletion] Account deleted by its owner');
      return res.json({ success: true, deleted: true });
    } catch (error) {
      await client.query('ROLLBACK').catch(() => {});
      logger.error('[AccountDeletion] Deletion failed', {
        errorCode: error?.code || 'unknown',
      });
      return res.status(500).json({
        error: 'Account deletion failed',
        code: 'ACCOUNT_DELETION_FAILED',
      });
    } finally {
      client.release();
    }
  },
);

export default router;

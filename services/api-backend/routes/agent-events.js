import express from 'express';
import rateLimit from 'express-rate-limit';
import { z } from 'zod';
import crypto from 'crypto';
import { getPool } from '../database/db-pool.js';
import dashboardWSManager from '../websocket/dashboard-ws.js';
import logger from '../logger.js';
import { validateSchema } from '../middleware/schema-validation.js';
import { resolveAgentWebhookSecret } from './openclaw-webhook-secret.js';

const router = express.Router();
// Same limit as the global pipeline limiter, applied here as well so every
// route on this router is visibly rate limited.
router.use(
  rateLimit({
    windowMs: 15 * 60 * 1000,
    max: 100,
    standardHeaders: true,
    legacyHeaders: false,
  }),
);

const agentEventBodySchema = z.object({
  agent_id: z.string().min(1),
  event_type: z.string().min(1),
  event_data: z.object({
    agent_name: z.string().optional(),
    agent_type: z.string().optional(),
  }).optional(),
  correlation_id: z.string().optional(),
});

// Canonical header is x-agent-signature. x-openclaw-signature is an alias
// for one release and is read only when the canonical header is absent.
function agentWebhookSignature(headers) {
  if (headers['x-agent-signature'] !== undefined) {
    return headers['x-agent-signature'];
  }
  return headers['x-openclaw-signature'];
}

// Middleware: Verify webhook signature over the raw request body (#895).
// The HMAC must cover the exact bytes the sender signed: re-serializing the
// parsed JSON changes whitespace, key order and escaping. The raw bytes come
// from the `captureRawBody` verify callback of the JSON parser
// (middleware/pipeline.js); without them the request is rejected.
export const verifyWebhookSignature = (req, res, next) => {
  const webhookSecret = resolveAgentWebhookSecret();
  const signature = agentWebhookSignature(req.headers);

  if (!webhookSecret) {
    // Fail closed: without a configured secret no event is accepted.
    logger.error('Agent webhook secret not configured', {
      agentId: req.body?.agent_id,
    });
    return res.status(500).json({ error: 'Webhook secret not configured' });
  }

  if (!Buffer.isBuffer(req.rawBody)) {
    logger.warn('Agent webhook received without a raw JSON body', {
      hasSignature: !!signature,
    });
    return res.status(401).json({ error: 'Invalid webhook signature' });
  }

  const expectedSignature = crypto
    .createHmac('sha256', webhookSecret)
    .update(req.rawBody)
    .digest('hex');

  const signatureOk =
    typeof signature === 'string' &&
    signature.length === expectedSignature.length &&
    crypto.timingSafeEqual(
      Buffer.from(signature, 'utf8'),
      Buffer.from(expectedSignature, 'utf8')
    );

  if (!signatureOk) {
    logger.warn('Invalid agent webhook signature', {
      hasSignature: !!signature,
      agentId: req.body?.agent_id,
    });
    return res.status(401).json({ error: 'Invalid webhook signature' });
  }
  next();
};

router.post('/', verifyWebhookSignature, validateSchema({ body: agentEventBodySchema }), async (req, res) => {
  logger.info('Received agent event request');
  const { agent_id, event_type, event_data, correlation_id } = req.body;
  const pool = getPool();

  try {
    // 1. Find or create agent
    let agentResult = await pool.query(
      'SELECT * FROM agents WHERE agent_id = $1',
      [agent_id],
    );
    let agent = agentResult.rows[0];

    // event_data is optional per the schema; dereferencing it directly throws
    // when the field is absent. Fall back to an empty object so the create /
    // status / broadcast paths keep their existing behaviour (#1536, item 4).
    const data = event_data ?? {};

    if (!agent) {
      // Create new agent
      const newAgentResult = await pool.query(
        `INSERT INTO agents (name, agent_id, type, status, avatar_url)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING *`,
        [
          data.agent_name || agent_id,
          agent_id,
          data.agent_type || 'custom',
          'idle',
          `https://api.dicebear.com/7.x/bottts/svg?seed=${agent_id}`,
        ],
      );
      agent = newAgentResult.rows[0];
    }

    // 2. Update agent status based on event
    const newStatus = determineAgentStatus(event_type, data);
    await pool.query(
      'UPDATE agents SET status = $1, updated_at = NOW() WHERE id = $2',
      [newStatus, agent.id],
    );

    // 3. Store event
    await pool.query(
      `INSERT INTO agent_events (agent_id, event_type, event_data, correlation_id)
       VALUES ($1, $2, $3, $4)`,
      [agent.id, event_type, JSON.stringify(data), correlation_id],
    );

    // 4. Update metrics (placeholder)
    // updateAgentMetrics(agent.id, event_type, event_data);

    // 5. Broadcast only to the owning user. Never fan out unowned agents.
    if (agent.user_id) {
      dashboardWSManager.broadcast(
        {
          type: 'agent_update',
          agent: {
            id: agent.id,
            agent_id: agent.agent_id,
            name: agent.name,
            status: newStatus,
            event: { event_type, event_data },
          },
        },
        agent.user_id,
      );
    } else {
      logger.warn('Skipping agent_update broadcast for unowned agent', {
        agentId: agent.agent_id,
      });
    }

    res.json({ success: true, agent_id: agent.id });
  } catch (error) {
    logger.error('Failed to process agent event', {
      error: error.message,
      stack: error.stack,
    });
    res.status(500).json({ error: 'Failed to process event' });
  }
});

function determineAgentStatus(eventType, _eventData) {
  switch (eventType) {
    case 'message:received':
    case 'message:thinking':
    case 'tool:start':
      return 'active';
    case 'tool:end':
    case 'reply':
      return 'idle';
    case 'error':
      return 'error';
    case 'agent:stopped':
      return 'offline';
    default:
      return 'idle';
  }
}

export default router;

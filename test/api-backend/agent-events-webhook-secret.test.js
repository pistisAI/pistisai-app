/**
 * Agent-events webhook uses a dedicated secret only — never JWT_SECRET.
 * AGENT_WEBHOOK_SECRET is canonical. OPENCLAW_WEBHOOK_SECRET is an alias
 * for one release.
 */

import { describe, it, expect, beforeEach, afterEach } from '@jest/globals';
import {
  resolveAgentWebhookSecret,
  resolveOpenClawWebhookSecret,
} from '../../services/api-backend/routes/openclaw-webhook-secret.js';

describe('resolveAgentWebhookSecret', () => {
  const saved = {};
  const keys = ['AGENT_WEBHOOK_SECRET', 'OPENCLAW_WEBHOOK_SECRET', 'JWT_SECRET'];

  beforeEach(() => {
    for (const key of keys) {
      saved[key] = process.env[key];
      delete process.env[key];
    }
  });

  afterEach(() => {
    for (const key of Object.keys(saved)) {
      if (saved[key] === undefined) {
        delete process.env[key];
      } else {
        process.env[key] = saved[key];
      }
    }
  });

  it('returns AGENT_WEBHOOK_SECRET when set', () => {
    process.env.AGENT_WEBHOOK_SECRET = 'agent-dedicated-secret';
    process.env.JWT_SECRET = 'jwt-should-not-be-used';
    expect(resolveAgentWebhookSecret()).toBe('agent-dedicated-secret');
  });

  it('prefers AGENT_WEBHOOK_SECRET over the OpenClaw alias', () => {
    process.env.AGENT_WEBHOOK_SECRET = 'agent-dedicated-secret';
    process.env.OPENCLAW_WEBHOOK_SECRET = 'openclaw-alias-secret';
    expect(resolveAgentWebhookSecret()).toBe('agent-dedicated-secret');
  });

  it('uses OPENCLAW_WEBHOOK_SECRET when the canonical secret is unset', () => {
    process.env.OPENCLAW_WEBHOOK_SECRET = 'openclaw-dedicated-secret';
    process.env.JWT_SECRET = 'jwt-should-not-be-used';
    expect(resolveAgentWebhookSecret()).toBe('openclaw-dedicated-secret');
    expect(resolveOpenClawWebhookSecret()).toBe('openclaw-dedicated-secret');
  });

  it('uses the OpenClaw alias when AGENT_WEBHOOK_SECRET is empty', () => {
    process.env.AGENT_WEBHOOK_SECRET = '';
    process.env.OPENCLAW_WEBHOOK_SECRET = 'openclaw-dedicated-secret';
    expect(resolveAgentWebhookSecret()).toBe('openclaw-dedicated-secret');
  });

  it('does not fall back to JWT_SECRET when both webhook secrets are unset', () => {
    process.env.JWT_SECRET = 'jwt-should-not-be-used';
    expect(resolveAgentWebhookSecret()).toBeNull();
    expect(resolveOpenClawWebhookSecret()).toBeNull();
  });

  it('returns null when neither secret is set', () => {
    expect(resolveAgentWebhookSecret()).toBeNull();
  });
});

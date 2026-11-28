/**
 * Agent-events webhook secret.
 *
 * Canonical name: AGENT_WEBHOOK_SECRET.
 * OPENCLAW_WEBHOOK_SECRET is an alias for one release and is used only when
 * the canonical value is missing or empty. Never fall back to JWT_SECRET.
 *
 * @param {NodeJS.ProcessEnv} [env]
 * @returns {string|null}
 */
export function resolveAgentWebhookSecret(env = process.env) {
  const primary = env.AGENT_WEBHOOK_SECRET;
  if (typeof primary === 'string' && primary.length > 0) {
    return primary;
  }
  const alias = env.OPENCLAW_WEBHOOK_SECRET;
  if (typeof alias === 'string' && alias.length > 0) {
    return alias;
  }
  return null;
}

/**
 * @deprecated Use resolveAgentWebhookSecret. Same result, kept for one release.
 * @param {NodeJS.ProcessEnv} [env]
 * @returns {string|null}
 */
export function resolveOpenClawWebhookSecret(env = process.env) {
  return resolveAgentWebhookSecret(env);
}

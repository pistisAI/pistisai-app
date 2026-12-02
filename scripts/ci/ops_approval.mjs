#!/usr/bin/env node
// Ops approval gate for development-agent actions (#1277, #1278, #1279).
// Policy: docs/governance/agent-ops-policy.json. Docs: docs/governance/AGENT_OPS_APPROVALS.md.
//
// CLI (all input via environment, never interpolated into shell):
//   ops_approval.mjs classify   needs OPS_ACTION; optional OPS_TIMEOUT_HOURS
//   ops_approval.mjs notify     needs OPS_REQUEST_ID, OPS_ACTION, OPS_REQUESTER, OPS_REASON,
//                               OPS_RUN_URL, OPS_DEADLINE; optional channel secrets
//   ops_approval.mjs deadline   needs OPS_DEADLINE (ISO time); exits 1 when passed
//   ops_approval.mjs audit      needs OPS_REQUEST_ID, OPS_ACTION, OPS_REQUESTER, OPS_DECISION
import { appendFileSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
export const DEFAULT_POLICY_PATH = resolve(here, '../../docs/governance/agent-ops-policy.json');

export function loadPolicy(path = DEFAULT_POLICY_PATH) {
  return JSON.parse(readFileSync(path, 'utf8'));
}

function matches(pattern, action) {
  return pattern.endsWith('*')
    ? action.startsWith(pattern.slice(0, -1))
    : pattern === action;
}

/**
 * Classify an action id. Default deny: unknown, empty or malformed ids need
 * approval. An approval-required match always beats a pre-approved match.
 */
export function classify(action, policy) {
  const id = typeof action === 'string' ? action.trim().toLowerCase() : '';
  const fallback = {
    action: id,
    decision: policy.default_decision,
    category: 'unlisted',
    reason: 'not listed in the policy (default deny)',
  };
  if (!/^[a-z0-9][a-z0-9._-]{0,79}$/.test(id)) return fallback;
  const hits = policy.categories.filter((c) => c.actions.some((p) => matches(p, id)));
  const strict = hits.find((c) => c.decision !== 'pre-approved');
  const hit = strict ?? hits[0];
  if (!hit) return fallback;
  return { action: id, decision: hit.decision, category: hit.id, reason: `matched category ${hit.id}` };
}

export function computeDeadline(now, hours) {
  const h = Number(hours);
  const safe = Number.isFinite(h) && h > 0 ? h : 24;
  return new Date(now.getTime() + safe * 3600 * 1000).toISOString();
}

export function buildMessage({ requestId, action, requester, reason, runUrl, deadline }) {
  return [
    'Ops approval requested',
    `Request: ${requestId}`,
    `Action: ${action}`,
    `Requested by: ${requester}`,
    `Reason: ${reason || '(none given)'}`,
    `Expires: ${deadline}`,
    `Decide (approve or reject) in GitHub: ${runUrl}`,
  ].join('\n');
}

/**
 * Send the request to every configured channel. A channel with a missing
 * secret is skipped and no request is made for it. `env` and `fetchImpl` are
 * injectable for tests. Secrets are never logged.
 */
export async function notify(message, env = process.env, fetchImpl = globalThis.fetch) {
  const results = [];
  const slack = env.OPS_APPROVAL_SLACK_WEBHOOK;
  const tgToken = env.OPS_APPROVAL_TELEGRAM_BOT_TOKEN;
  const tgChat = env.OPS_APPROVAL_TELEGRAM_CHAT_ID;
  const post = async (channel, url, body) => {
    try {
      const res = await fetchImpl(url, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify(body),
      });
      results.push({ channel, status: res.ok ? 'sent' : `failed-http-${res.status}` });
    } catch (err) {
      results.push({ channel, status: `failed-${err?.name ?? 'error'}` });
    }
  };
  if (slack) await post('slack', slack, { text: message });
  else results.push({ channel: 'slack', status: 'skipped-not-configured' });
  if (tgToken && tgChat) {
    await post('telegram', `https://api.telegram.org/bot${tgToken}/sendMessage`, {
      chat_id: tgChat,
      text: message,
    });
  } else results.push({ channel: 'telegram', status: 'skipped-not-configured' });
  return results;
}

export function auditRecord(fields, now = new Date()) {
  const { requestId, action, requester, decision, category = '', channels = [], deadline = '' } = fields;
  return {
    ts: now.toISOString(),
    request_id: requestId,
    action,
    requester,
    category,
    decision,
    channels,
    deadline,
  };
}

export function deadlinePassed(deadline, now = new Date()) {
  const t = Date.parse(deadline);
  return !Number.isFinite(t) || now.getTime() > t;
}

function out(name, value) {
  if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, `${name}=${value}\n`);
}

function summary(lines) {
  if (process.env.GITHUB_STEP_SUMMARY) appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${lines.join('\n')}\n`);
}

export function writeAudit(rec) {
  const line = JSON.stringify(rec);
  console.log(`OPS_AUDIT ${line}`);
  if (process.env.OPS_AUDIT_FILE) appendFileSync(process.env.OPS_AUDIT_FILE, `${line}\n`);
  summary([`- \`${rec.ts}\` ${rec.decision}: action \`${rec.action}\` by \`${rec.requester}\` (request \`${rec.request_id}\`)`]);
}

export async function main(cmd, env = process.env) {
  const base = {
    requestId: env.OPS_REQUEST_ID ?? '',
    action: env.OPS_ACTION ?? '',
    requester: env.OPS_REQUESTER ?? '',
  };
  if (cmd === 'classify') {
    const policy = loadPolicy();
    const c = classify(base.action, policy);
    out('decision', c.decision);
    out('category', c.category);
    out('action', c.action);
    out('deadline', computeDeadline(new Date(), env.OPS_TIMEOUT_HOURS || policy.default_timeout_hours));
    summary(['### Ops approval: classification', `Action \`${c.action || '(empty)'}\`: **${c.decision}** (${c.reason})`, '']);
    if (c.decision === 'pre-approved') {
      writeAudit(auditRecord({ ...base, action: c.action, category: c.category, decision: 'pre-approved' }));
    }
    return 0;
  }
  if (cmd === 'notify') {
    const channels = await notify(
      buildMessage({ ...base, reason: env.OPS_REASON, runUrl: env.OPS_RUN_URL, deadline: env.OPS_DEADLINE }),
      env,
    );
    channels.forEach((r) => console.log(`notify ${r.channel}: ${r.status}`));
    writeAudit(auditRecord({ ...base, decision: 'requested', deadline: env.OPS_DEADLINE, channels }));
    return 0;
  }
  if (cmd === 'deadline') {
    const passed = deadlinePassed(env.OPS_DEADLINE ?? '');
    out('expired', passed ? 'true' : 'false');
    if (passed) console.log('::error::Approval window has closed; request expired.');
    return passed ? 1 : 0;
  }
  if (cmd === 'audit') {
    writeAudit(auditRecord({ ...base, decision: env.OPS_DECISION ?? 'unknown', deadline: env.OPS_DEADLINE }));
    return 0;
  }
  console.error('usage: ops_approval.mjs classify|notify|deadline|audit');
  return 2;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main(process.argv[2]).then((code) => process.exit(code));
}

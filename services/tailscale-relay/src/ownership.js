// Device-ownership check for the Tailscale relay (#1155).
//
// The relay asks api-backend whether the token's subject owns a registered
// device with the requested Tailscale address. Every failure (network error,
// timeout, non-200, unexpected body) counts as "not owned": the relay fails
// closed. Only positive answers are cached, briefly. Nothing here logs the
// subject or the address.

export const OWNER_CHECK_PATH = '/internal/relay/device-owner';
const DEFAULT_TIMEOUT_MS = 3000;
const DEFAULT_CACHE_TTL_MS = 30_000;
const MAX_CACHE_ENTRIES = 1000;

/**
 * @param {{
 *   baseUrl: string,
 *   secret: string,
 *   fetchImpl?: typeof fetch,
 *   timeoutMs?: number,
 *   cacheTtlMs?: number,
 *   now?: () => number,
 * }} options
 * @returns {(subject: string, targetIp: string) => Promise<boolean>}
 */
export function createOwnershipChecker({
  baseUrl,
  secret,
  fetchImpl = fetch,
  timeoutMs = DEFAULT_TIMEOUT_MS,
  cacheTtlMs = DEFAULT_CACHE_TTL_MS,
  now = Date.now,
}) {
  if (typeof baseUrl !== 'string' || baseUrl.length === 0) {
    throw new Error('Ownership check needs a backend URL');
  }
  if (typeof secret !== 'string' || secret.length === 0) {
    throw new Error('Ownership check needs a shared secret');
  }
  const endpoint = new URL(OWNER_CHECK_PATH, baseUrl).href;
  const allowedUntil = new Map();

  return async function isOwner(subject, targetIp) {
    const key = JSON.stringify([subject, targetIp]);
    const cached = allowedUntil.get(key);
    if (cached !== undefined && cached > now()) {
      return true;
    }
    allowedUntil.delete(key);
    try {
      const response = await fetchImpl(endpoint, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'X-Relay-Internal-Secret': secret,
        },
        body: JSON.stringify({ subject, targetIp }),
        redirect: 'error',
        signal: AbortSignal.timeout(timeoutMs),
      });
      if (!response.ok) {
        return false;
      }
      const body = await response.json();
      if (body?.allowed !== true) {
        return false;
      }
      if (allowedUntil.size >= MAX_CACHE_ENTRIES) {
        allowedUntil.clear();
      }
      allowedUntil.set(key, now() + cacheTtlMs);
      return true;
    } catch {
      return false;
    }
  };
}

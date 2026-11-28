/**
 * Cloudflare Access JWT validation for the streaming proxy (proxy-server.js).
 *
 * Defense in depth: Cloudflare Access stays in front of the route and the
 * proxy also verifies the token it forwards. Same configuration names and
 * checks as services/api-backend (CF_ACCESS_TEAM_DOMAIN, CF_ACCESS_AUD):
 * RS256 signature from the team JWKS, issuer https://<team domain>, audience
 * equal to the application AUD, and expiry.
 *
 * Rollout policy (see resolveCfAccessConfig):
 *  - both variables set        -> enforce; missing or invalid token => 401
 *  - neither set               -> not enforced, loud startup warning
 *  - only one of the two set   -> startup error (half a configuration would
 *                                 otherwise run silently open or closed)
 */
import jwt from 'jsonwebtoken';

// Same shape check as api-backend: kids are short opaque identifiers.
const KID_PATTERN = /^[A-Za-z0-9._~+/=-]{1,128}$/;

// Paths that never need a token: liveness probes, and /stats which has its
// own bearer-token check (stats-auth.js) and is called without a CF token.
export const CF_ACCESS_EXEMPT_PATHS = Object.freeze(['/health', '/stats']);

/**
 * @param {Record<string, string|undefined>} [env]
 * @returns {{enforced: boolean, teamDomain?: string, audience?: string,
 *   issuer?: string, jwksUri?: string, warning?: string}}
 * @throws {Error} when exactly one of the two required variables is set
 */
export function resolveCfAccessConfig(env = process.env) {
  const teamDomain = (env.CF_ACCESS_TEAM_DOMAIN || '')
    .trim()
    .replace(/^https?:\/\//, '')
    .replace(/\/$/, '');
  const audience = (env.CF_ACCESS_AUD || '').trim();

  if (!teamDomain && !audience) {
    return {
      enforced: false,
      warning:
        'CF_ACCESS_TEAM_DOMAIN and CF_ACCESS_AUD are not set: the streaming ' +
        'proxy is NOT validating Cloudflare Access tokens and relies on ' +
        'Cloudflare Access in front of it. Set both to enforce server-side ' +
        'validation.',
    };
  }

  const missing = [];
  if (!teamDomain) {
    missing.push('CF_ACCESS_TEAM_DOMAIN');
  }
  if (!audience) {
    missing.push('CF_ACCESS_AUD');
  }
  if (missing.length > 0) {
    throw new Error(
      `Incomplete Cloudflare Access configuration: missing ${missing.join(', ')}. ` +
        'Set both CF_ACCESS_TEAM_DOMAIN and CF_ACCESS_AUD, or neither.',
    );
  }

  return {
    enforced: true,
    teamDomain,
    audience,
    issuer: `https://${teamDomain}`,
    jwksUri:
      (env.CF_ACCESS_JWKS_URI || '').trim() ||
      `https://${teamDomain}/cdn-cgi/access/certs`,
  };
}

/**
 * Build a verifier: (token) => Promise<jwt payload>, rejecting when invalid.
 * @param {{audience: string, issuer: string, jwksUri: string}} config
 * @param {{getSigningKey?: (kid: string) => Promise<string>}} [deps]
 */
export function createCfAccessVerifier(config, deps = {}) {
  // jwks-rsa is loaded on first use so importing this module stays cheap and
  // unit tests can inject keys without loading it.
  let client = null;
  const getSigningKey =
    deps.getSigningKey ||
    (async(kid) => {
      if (!client) {
        const { default: jwksClient } = await import('jwks-rsa');
        client = jwksClient({
          jwksUri: config.jwksUri,
          cache: true,
          cacheMaxAge: 10 * 60 * 60 * 1000,
          rateLimit: true,
          jwksRequestsPerMinute: 10,
        });
      }
      return (await client.getSigningKey(kid)).getPublicKey();
    });

  const getKey = (header, callback) => {
    const kid = header?.kid;
    if (typeof kid !== 'string' || !KID_PATTERN.test(kid)) {
      callback(new Error('Token key id (kid) is missing or malformed'));
      return;
    }
    getSigningKey(kid).then(
      (key) => callback(null, key),
      (err) => callback(err),
    );
  };

  return (token) =>
    new Promise((resolve, reject) => {
      jwt.verify(
        token,
        getKey,
        {
          algorithms: ['RS256'],
          issuer: config.issuer,
          audience: config.audience,
        },
        (err, payload) => {
          if (err) {
            reject(err);
          } else {
            resolve(payload);
          }
        },
      );
    });
}

/**
 * Cloudflare sets Cf-Access-Jwt-Assertion at the edge; API clients may send
 * the same JWT as a bearer token (what api-backend reads).
 * @param {Record<string, string|string[]|undefined>} headers
 * @returns {string|null}
 */
export function extractCfAccessToken(headers) {
  const first = (value) => (Array.isArray(value) ? value[0] : value);
  const assertion = first(headers?.['cf-access-jwt-assertion']);
  if (typeof assertion === 'string' && assertion.trim()) {
    return assertion.trim();
  }
  const auth = first(headers?.authorization);
  if (typeof auth === 'string' && auth.startsWith('Bearer ')) {
    const token = auth.slice('Bearer '.length).trim();
    return token || null;
  }
  return null;
}

/**
 * Decide whether a request may proceed.
 * @param {{pathname: string, headers: object, verify: Function|null}} args
 *   verify is null when enforcement is off.
 * @returns {Promise<{allowed: true}|{allowed: false, status: 401, error: string}>}
 */
export async function authorizeRequest({ pathname, headers, verify }) {
  if (!verify || CF_ACCESS_EXEMPT_PATHS.includes(pathname)) {
    return { allowed: true };
  }
  const token = extractCfAccessToken(headers);
  if (!token) {
    return { allowed: false, status: 401, error: 'Missing access token' };
  }
  try {
    await verify(token);
    return { allowed: true };
  } catch {
    // Reason is not echoed: it can reveal key ids and config details.
    return { allowed: false, status: 401, error: 'Invalid access token' };
  }
}

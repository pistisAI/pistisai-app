// Pure input checks for the Tailscale relay. Kept free of I/O so they can be
// unit-tested without starting the server.
import net from 'node:net';
import jwt from 'jsonwebtoken';

// The placeholder shipped in config/docker-compose.env.example. A relay
// started with it would accept tokens anyone can mint.
export const EXAMPLE_JWT_SECRET = 'your-super-secret-jwt-key-change-this';

// Port and path on the target device are fixed; the caller only picks the
// device address.
export const TARGET_PORT = 11434;
export const TARGET_PATH = '/api/generate';

/**
 * Returns an error message when the secret must not be used, otherwise null.
 * @param {string | undefined} secret
 * @returns {string | null}
 */
export function checkJwtSecret(secret) {
  if (typeof secret !== 'string' || secret.length === 0) {
    return 'JWT_SECRET environment variable is required';
  }
  if (secret === EXAMPLE_JWT_SECRET || secret.includes('change-this')) {
    return 'JWT_SECRET still holds the example placeholder; set a real secret';
  }
  return null;
}

/**
 * Accepts only a plain IPv4 address inside the Tailscale CGNAT range
 * 100.64.0.0/10. Anything else (hostnames, ports, paths, other ranges,
 * IPv6) is rejected.
 * @param {unknown} value
 * @returns {string | null} the address, or null when it is not allowed
 */
export function validateTargetIp(value) {
  if (typeof value !== 'string' || !net.isIPv4(value)) {
    return null;
  }
  const [first, second] = value.split('.').map(Number);
  // 100.64.0.0/10 covers 100.64.0.0 - 100.127.255.255.
  if (first !== 100 || second < 64 || second > 127) {
    return null;
  }
  return value;
}

/**
 * Normalises a socket peer address for comparison: trims whitespace, strips
 * brackets around IPv6, strips an IPv4-mapped `::ffff:` prefix, lowercases.
 * Returns null when the value is not a usable IP address.
 * @param {unknown} value
 * @returns {string | null}
 */
export function normalisePeerAddress(value) {
  if (typeof value !== 'string') {
    return null;
  }
  let addr = value.trim().toLowerCase();
  if (addr.startsWith('[') && addr.endsWith(']')) {
    addr = addr.slice(1, -1).trim();
  }
  if (addr.startsWith('::ffff:') && net.isIPv4(addr.slice(7))) {
    addr = addr.slice(7);
  }
  return net.isIP(addr) ? addr : null;
}

/**
 * True when an IPv4 address falls inside an IPv4 CIDR block.
 * @param {string} ip dotted-quad, already normalised
 * @param {string} cidr e.g. '172.16.0.0/12'
 * @returns {boolean}
 */
function ipv4InCidr(ip, cidr) {
  const [network, bitsRaw] = String(cidr).split('/');
  const bits = Number(bitsRaw);
  if (!net.isIPv4(ip) || !net.isIPv4(network) || !Number.isInteger(bits) || bits < 0 || bits > 32) {
    return false;
  }
  const toInt = (a) => a.split('.').reduce((acc, oct) => ((acc << 8) + Number(oct)) >>> 0, 0);
  const mask = bits === 0 ? 0 : (0xffffffff << (32 - bits)) >>> 0;
  return (toInt(ip) & mask) === (toInt(network) & mask);
}

/**
 * True when `ip` is one of the proxies we accept a forwarded peer from.
 * Only these may speak for the client; anyone else's X-Real-IP is ignored,
 * because a header is a claim the caller can write.
 * @param {string} ip normalised address
 * @param {string[]} cidrs
 * @returns {boolean}
 */
export function isTrustedProxy(ip, cidrs) {
  if (!net.isIPv4(ip)) {
    // Only loopback IPv6 is expected as a local proxy.
    return ip === '::1' && cidrs.some((c) => c === '::1' || c === '::1/128');
  }
  return cidrs.some((cidr) => ipv4InCidr(ip, cidr));
}

/**
 * The peer address the relay should judge a claim against.
 *
 * The relay runs behind nginx (`proxy_pass … /tailscale/ws`), so the socket
 * peer is always the proxy. When the socket peer is a trusted proxy, the
 * address nginx observed is taken from X-Real-IP (or the first
 * X-Forwarded-For hop). When it is not a trusted proxy the header is ignored
 * and the socket address stands — otherwise any caller could name itself.
 * @param {{ socket?: { remoteAddress?: string }, headers?: Record<string, unknown> }} req
 * @param {string[]} trustedProxyCidrs
 * @returns {string | null}
 */
export function peerAddressFromRequest(req, trustedProxyCidrs) {
  const direct = normalisePeerAddress(req?.socket?.remoteAddress);
  if (!direct || !isTrustedProxy(direct, trustedProxyCidrs)) {
    return direct;
  }
  const raw = req?.headers?.['x-real-ip'];
  const header = Array.isArray(raw) ? raw[0] : raw;
  const forwarded = typeof header === 'string' ? header.split(',')[0] : null;
  return normalisePeerAddress(forwarded) ?? direct;
}

/**
 * Builds the forward URL from fixed parts and a validated address.
 * @param {unknown} targetIp
 * @returns {URL}
 */
export function buildTargetUrl(targetIp) {
  const ip = validateTargetIp(targetIp);
  if (!ip) {
    throw new Error('Invalid target address');
  }
  const url = new URL('http://localhost/');
  url.hostname = ip;
  url.port = String(TARGET_PORT);
  url.pathname = TARGET_PATH;
  return url;
}

/**
 * Verifies a relay token: HS256 only, must carry an expiry and a subject.
 * Throws when the token is not acceptable.
 * @param {unknown} token
 * @param {string} secret
 * @returns {{ userId: string, claims: object }}
 */
export function verifyRelayToken(token, secret) {
  if (typeof token !== 'string' || token.length === 0) {
    throw new Error('Missing token');
  }
  const claims = jwt.verify(token, secret, { algorithms: ['HS256'] });
  if (typeof claims !== 'object' || claims === null) {
    throw new Error('Token payload must be an object');
  }
  if (typeof claims.exp !== 'number') {
    throw new Error('Token must carry an expiry');
  }
  const userId = claims.sub || claims.userId;
  if (typeof userId !== 'string' || userId.length === 0) {
    throw new Error('Token must carry a subject');
  }
  return { userId, claims };
}

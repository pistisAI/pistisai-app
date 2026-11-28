/**
 * streaming-proxy validates Cloudflare Access tokens server-side
 * (defense in depth behind Cloudflare Access). Unit tests for the module and
 * an end-to-end run of proxy-server.js against a local JWKS endpoint.
 */

import { describe, it, expect, beforeAll, afterAll } from '@jest/globals';
import crypto from 'crypto';
import http from 'http';
import { spawn } from 'child_process';
import { fileURLToPath } from 'url';
import path from 'path';
import jwt from '../../services/streaming-proxy/node_modules/jsonwebtoken/index.js';
import {
  authorizeRequest,
  createCfAccessVerifier,
  extractCfAccessToken,
  resolveCfAccessConfig,
} from '../../services/streaming-proxy/cf-access-auth.js';

const serviceDir = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '../../services/streaming-proxy',
);

const TEAM = 'example-team.cloudflareaccess.com';
const AUD = 'test-audience-tag';
const ISSUER = `https://${TEAM}`;
const KID = 'test-key-1';

const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', {
  modulusLength: 2048,
});
const other = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });

function sign(overrides = {}, key = privateKey, kid = KID) {
  return jwt.sign(
    { sub: 'user-1', email: 'dev@example.com', ...overrides },
    key,
    {
      algorithm: 'RS256',
      keyid: kid,
      issuer: ISSUER,
      audience: AUD,
      expiresIn: 300,
      ...(overrides.__opts || {}),
    },
  );
}

const publicPem = publicKey.export({ type: 'spki', format: 'pem' });
const verifier = createCfAccessVerifier(
  { audience: AUD, issuer: ISSUER, jwksUri: 'unused' },
  {
    getSigningKey: async(kid) => {
      if (kid !== KID) {
        throw new Error('unknown kid');
      }
      return publicPem;
    },
  },
);

describe('resolveCfAccessConfig', () => {
  it('enforces when both variables are set (api-backend names)', () => {
    const cfg = resolveCfAccessConfig({
      CF_ACCESS_TEAM_DOMAIN: `https://${TEAM}/`,
      CF_ACCESS_AUD: AUD,
    });
    expect(cfg.enforced).toBe(true);
    expect(cfg.issuer).toBe(ISSUER);
    expect(cfg.jwksUri).toBe(`https://${TEAM}/cdn-cgi/access/certs`);
  });

  it('does not enforce, and warns, when neither is set', () => {
    const cfg = resolveCfAccessConfig({});
    expect(cfg.enforced).toBe(false);
    expect(cfg.warning).toMatch(/NOT validating/);
  });

  it('throws when only one variable is set', () => {
    expect(() => resolveCfAccessConfig({ CF_ACCESS_AUD: AUD })).toThrow(
      /CF_ACCESS_TEAM_DOMAIN/,
    );
    expect(() =>
      resolveCfAccessConfig({ CF_ACCESS_TEAM_DOMAIN: TEAM }),
    ).toThrow(/CF_ACCESS_AUD/);
  });
});

describe('extractCfAccessToken', () => {
  it('reads Cf-Access-Jwt-Assertion, then Bearer', () => {
    expect(extractCfAccessToken({ 'cf-access-jwt-assertion': 'abc' })).toBe(
      'abc',
    );
    expect(extractCfAccessToken({ authorization: 'Bearer xyz' })).toBe('xyz');
    expect(extractCfAccessToken({ authorization: 'Basic xyz' })).toBeNull();
    expect(extractCfAccessToken({})).toBeNull();
  });
});

describe('authorizeRequest (enforced)', () => {
  const run = (pathname, headers) =>
    authorizeRequest({ pathname, headers, verify: verifier });

  it('accepts a valid token from either header', async() => {
    const token = sign();
    expect(
      (await run('/test-tunnel', { 'cf-access-jwt-assertion': token }))
        .allowed,
    ).toBe(true);
    expect(
      (await run('/test-tunnel', { authorization: `Bearer ${token}` })).allowed,
    ).toBe(true);
  });

  it('rejects a missing token with 401', async() => {
    const r = await run('/test-tunnel', {});
    expect(r).toMatchObject({ allowed: false, status: 401 });
  });

  it('rejects garbage, wrong signature, expired, wrong audience, wrong issuer', async() => {
    const bad = [
      'not-a-jwt',
      sign({}, other.privateKey),
      sign({ __opts: { expiresIn: -60 } }),
      sign({ __opts: { audience: 'another-app' } }),
      sign({ __opts: { issuer: 'https://evil.example.com' } }),
      sign({}, privateKey, 'unknown-kid'),
    ];
    for (const token of bad) {
      const r = await run('/test-tunnel', { 'cf-access-jwt-assertion': token });
      expect(r).toMatchObject({ allowed: false, status: 401 });
    }
  });

  it('rejects an unsigned (alg none) token', async() => {
    const none = jwt.sign({ sub: 'x', aud: AUD, iss: ISSUER }, '', {
      algorithm: 'none',
    });
    const r = await run('/test-tunnel', { 'cf-access-jwt-assertion': none });
    expect(r.allowed).toBe(false);
  });

  it('keeps /health and /stats open to the token check', async() => {
    expect((await run('/health', {})).allowed).toBe(true);
    expect((await run('/stats', {})).allowed).toBe(true);
  });
});

describe('authorizeRequest (not configured)', () => {
  it('lets everything through when verification is off', async() => {
    const r = await authorizeRequest({
      pathname: '/test-tunnel',
      headers: {},
      verify: null,
    });
    expect(r.allowed).toBe(true);
  });
});

describe('proxy-server.js end to end', () => {
  let jwks;
  let jwksUrl;

  beforeAll(async() => {
    const jwk = publicKey.export({ format: 'jwk' });
    jwks = http.createServer((req, res) => {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(
        JSON.stringify({ keys: [{ ...jwk, kid: KID, alg: 'RS256', use: 'sig' }] }),
      );
    });
    await new Promise((r) => jwks.listen(0, '127.0.0.1', r));
    jwksUrl = `http://127.0.0.1:${jwks.address().port}/certs`;
  });

  afterAll(async() => {
    await new Promise((r) => jwks.close(r));
  });

  async function freePort() {
    const s = http.createServer();
    await new Promise((r) => s.listen(0, '127.0.0.1', r));
    const { port } = s.address();
    await new Promise((r) => s.close(r));
    return port;
  }

  async function withProxy(env, fn) {
    const port = await freePort();
    const child = spawn(process.execPath, ['proxy-server.js'], {
      cwd: serviceDir,
      env: {
        PATH: process.env.PATH,
        PORT: String(port),
        LOG_LEVEL: 'warn',
        ...env,
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let output = '';
    child.stdout.on('data', (d) => (output += d));
    child.stderr.on('data', (d) => (output += d));
    const exited = new Promise((r) => child.on('exit', (code) => r(code)));
    try {
      const base = `http://127.0.0.1:${port}`;
      for (let i = 0; i < 100; i++) {
        try {
          await fetch(`${base}/health`);
          break;
        } catch {
          await new Promise((r) => setTimeout(r, 100));
        }
      }
      await fn(base, () => output);
    } finally {
      child.kill('SIGKILL');
      await exited;
    }
  }

  it('enforces tokens, keeps /health open', async() => {
    await withProxy(
      {
        CF_ACCESS_TEAM_DOMAIN: TEAM,
        CF_ACCESS_AUD: AUD,
        CF_ACCESS_JWKS_URI: jwksUrl,
      },
      async(base) => {
        expect((await fetch(`${base}/health`)).status).toBe(200);
        expect((await fetch(`${base}/test-tunnel`)).status).toBe(401);
        expect(
          (
            await fetch(`${base}/test-tunnel`, {
              headers: { 'Cf-Access-Jwt-Assertion': 'garbage' },
            })
          ).status,
        ).toBe(401);
        expect(
          (
            await fetch(`${base}/test-tunnel`, {
              headers: {
                'Cf-Access-Jwt-Assertion': sign({
                  __opts: { audience: 'another-app' },
                }),
              },
            })
          ).status,
        ).toBe(401);
        // Valid token reaches the route (503: tunnel not configured here).
        const ok = await fetch(`${base}/test-tunnel`, {
          headers: { 'Cf-Access-Jwt-Assertion': sign() },
        });
        expect(ok.status).toBe(503);
      },
    );
  }, 30000);

  it('without configuration keeps current behaviour and warns', async() => {
    await withProxy({}, async(base, output) => {
      expect((await fetch(`${base}/health`)).status).toBe(200);
      expect((await fetch(`${base}/test-tunnel`)).status).toBe(503);
      expect(output()).toMatch(/NOT validating Cloudflare Access/);
    });
  }, 30000);

  it('refuses to start with a half configuration', async() => {
    const child = spawn(process.execPath, ['proxy-server.js'], {
      cwd: serviceDir,
      env: { PATH: process.env.PATH, PORT: '0', CF_ACCESS_AUD: AUD },
      stdio: 'ignore',
    });
    const code = await new Promise((r) => child.on('exit', r));
    expect(code).toBe(1);
  }, 30000);
});

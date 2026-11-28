import express from 'express';
import http from 'http';
import { pathToFileURL } from 'node:url';
import { WebSocketServer } from 'ws';
import fetch from 'node-fetch';
import {
  buildTargetUrl,
  checkJwtSecret,
  validateTargetIp,
  verifyRelayToken,
} from './relay-checks.js';
import { createOwnershipChecker } from './ownership.js';

const FORWARD_ERROR = 'Failed to forward to target device';

/**
 * Creates the relay HTTP server (not yet listening).
 * `isDeviceOwner(userId, targetIp)` must resolve true only when the user owns
 * a registered device with that address (see ownership.js). When it is null
 * (RELAY_INTERNAL_SECRET not set) the relay still starts, reports itself as
 * not configured on /health and closes every connection with 1008.
 * @param {{ jwtSecret: string, isDeviceOwner: ((userId: string, targetIp: string) => Promise<boolean>) | null, fetchImpl?: typeof fetch, logger?: Console }} options
 */
export function createRelayServer({ jwtSecret, isDeviceOwner, fetchImpl = fetch, logger = console }) {
  const configured = typeof isDeviceOwner === 'function';
  const secretError = checkJwtSecret(jwtSecret);
  if (secretError) {
    throw new Error(secretError);
  }

  const app = express();
  const server = http.createServer(app);

  app.get('/health', (req, res) => {
    res.send({
      status: configured ? 'healthy' : 'not_configured',
      configured,
      timestamp: new Date().toISOString(),
    });
  });

  // WebSocket server for Tailscale connections
  const wss = new WebSocketServer({
    server,
    path: '/tailscale/ws'
  });

  wss.on('connection', (ws, req) => {
    const url = new URL(req.url, 'http://relay.invalid');
    if (!configured) {
      ws.close(1008, 'Relay not configured');
      return;
    }
    const token = url.searchParams.get('token');
    const rawTarget = url.searchParams.get('targetIp');

    if (!token || !rawTarget) {
      ws.close(1008, 'Missing token or targetIp');
      return;
    }

    let userId;
    try {
      ({ userId } = verifyRelayToken(token, jwtSecret));
    } catch {
      logger.error('Tailscale Relay: Auth failed');
      ws.close(1008, 'Authentication failed');
      return;
    }

    const targetIp = validateTargetIp(rawTarget);
    if (!targetIp) {
      logger.error('Tailscale Relay: Rejected invalid target');
      ws.close(1008, 'Invalid targetIp');
      return;
    }
    const targetUrl = buildTargetUrl(targetIp);

    // Ownership is checked once per connection. Messages that arrive while the
    // check runs wait for it; they are dropped if the check fails.
    const authorized = (async () => {
      try {
        return (await isDeviceOwner(userId, targetIp)) === true;
      } catch {
        return false;
      }
    })();
    authorized.then((ok) => {
      if (!ok) {
        logger.error('Tailscale Relay: Rejected target not owned by token user');
        ws.close(1008, 'Target not permitted');
      }
    });

    ws.on('message', async (message) => {
      if (!(await authorized)) {
        return;
      }
      try {
        // Forward request to Ollama on the Tailscale device (fixed port/path).
        const response = await fetchImpl(targetUrl.href, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: message,
          redirect: 'error'
        });

        const data = Buffer.from(await response.arrayBuffer());
        ws.send(data);
      } catch (error) {
        logger.error('Tailscale Relay: Forward error', error.name);
        ws.send(JSON.stringify({ error: FORWARD_ERROR }));
      }
    });
  });

  return server;
}

function isMainModule() {
  return Boolean(process.argv[1]) && import.meta.url === pathToFileURL(process.argv[1]).href;
}

if (isMainModule()) {
  const jwtSecret = process.env.JWT_SECRET;
  const secretError = checkJwtSecret(jwtSecret);
  if (secretError) {
    console.error(`Tailscale Relay: ${secretError}. Refusing to start.`);
    process.exit(1);
  }
  const backendUrl = process.env.RELAY_BACKEND_URL || 'http://api-backend:8080';
  const internalSecret = process.env.RELAY_INTERNAL_SECRET;
  let isDeviceOwner = null;
  if (internalSecret) {
    isDeviceOwner = createOwnershipChecker({ baseUrl: backendUrl, secret: internalSecret });
  } else {
    console.error(
      'Tailscale Relay: RELAY_INTERNAL_SECRET is not set. Starting, but every relay connection will be rejected until it is set.'
    );
  }
  const PORT = process.env.PORT || 3002;
  createRelayServer({ jwtSecret, isDeviceOwner }).listen(PORT, () => {
    console.log(`Tailscale Relay listening on port ${PORT}`);
  });
}

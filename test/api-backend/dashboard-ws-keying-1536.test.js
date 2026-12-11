/**
 * #1536 item 6: the dashboard WebSocket client key and the broadcast key are
 * the same value (agents.user_id), so a broadcast cannot miss a connected
 * client.
 */
import { describe, it, expect, beforeEach, jest } from "@jest/globals";

const mockValidateWs = jest.fn();
const mockResolveUserId = jest.fn();
const mockQuery = jest.fn();

jest.unstable_mockModule(
  "../../services/api-backend/middleware/auth.js",
  () => ({
    getAuthService: () => ({
      validateTokenForWebSocket: mockValidateWs,
      resolveUserId: mockResolveUserId,
    }),
  }),
);
jest.unstable_mockModule(
  "../../services/api-backend/database/db-pool.js",
  () => ({
    default: { query: mockQuery },
    getPool: () => ({ query: mockQuery }),
    closePool: jest.fn(),
  }),
);

const dashboardWS = (
  await import("../../services/api-backend/websocket/dashboard-ws.js")
).default;

describe("dashboard WebSocket keying (#1536)", () => {
  const logger = { info: jest.fn(), error: jest.fn(), warn: jest.fn() };
  const socket = () => ({ write: jest.fn(), destroy: jest.fn() });
  const upgradeRequest = () => ({
    url: "/ws/dashboard?token=t",
    headers: { host: "api.example.com" },
  });

  beforeEach(() => {
    jest.clearAllMocks();
    mockValidateWs.mockReset();
    mockResolveUserId.mockReset();
    mockQuery.mockResolvedValue({ rows: [] });
    dashboardWS.clients = new Map();
    // Real WebSocketServer (noServer) so the real 'connection' handler runs.
    dashboardWS.initialize({}, logger);
    // Skip the socket handshake: hand the fake client straight to 'connection'.
    dashboardWS.wss.handleUpgrade = (req, _s, _h, cb) => cb(fakeClient());
  });

  let lastClient;
  function fakeClient() {
    lastClient = { readyState: 1, send: jest.fn(), on: jest.fn() };
    return lastClient;
  }

  it("registers the client under agents.user_id, not the Access subject", async () => {
    mockValidateWs.mockResolvedValueOnce({ sub: "access-sub-A" });
    mockResolveUserId.mockResolvedValueOnce("internal-user-1");

    await dashboardWS.handleUpgrade(
      upgradeRequest(),
      socket(),
      Buffer.alloc(0),
    );

    expect(dashboardWS.clients.has("internal-user-1")).toBe(true);
    expect(dashboardWS.clients.has("access-sub-A")).toBe(false);
  });

  it("a broadcast to agents.user_id reaches a client whose Access subject differs", async () => {
    mockValidateWs.mockResolvedValueOnce({ sub: "access-sub-A" });
    mockResolveUserId.mockResolvedValueOnce("internal-user-1");
    await dashboardWS.handleUpgrade(
      upgradeRequest(),
      socket(),
      Buffer.alloc(0),
    );
    lastClient.send.mockClear();

    dashboardWS.broadcast({ type: "agent_update" }, "internal-user-1");

    expect(lastClient.send).toHaveBeenCalledWith('{"type":"agent_update"}');
  });

  it("two Access subjects of one user share one key", async () => {
    for (const sub of ["access-sub-A", "access-sub-B"]) {
      mockValidateWs.mockResolvedValueOnce({ sub });
      mockResolveUserId.mockResolvedValueOnce("internal-user-1");
      await dashboardWS.handleUpgrade(
        upgradeRequest(),
        socket(),
        Buffer.alloc(0),
      );
    }

    expect(dashboardWS.clients.size).toBe(1);
    expect(dashboardWS.clients.get("internal-user-1").size).toBe(2);
  });

  it("refuses the upgrade when the subject maps to no user", async () => {
    mockValidateWs.mockResolvedValueOnce({ sub: "access-sub-B" });
    mockResolveUserId.mockResolvedValueOnce(null);
    const sock = socket();

    await dashboardWS.handleUpgrade(upgradeRequest(), sock, Buffer.alloc(0));

    expect(sock.write).toHaveBeenCalledWith(expect.stringContaining("401"));
    expect(dashboardWS.clients.size).toBe(0);
  });
});

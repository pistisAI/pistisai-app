/**
 * Access identity linking: same email + new Access sub must map to one user
 * without overwriting users.access_subject (which would orphan prior data).
 */

import { jest, describe, it, expect, beforeEach, afterEach } from "@jest/globals";
import { AuthService } from "../../services/api-backend/auth/auth-service.js";

describe("AuthService Access identity linking", () => {
  let auth;
  let queries;

  beforeEach(() => {
    process.env.CF_ACCESS_TEAM_DOMAIN = "pistisai.cloudflareaccess.com";
    process.env.CF_ACCESS_AUD = "test-aud";
    auth = new AuthService({});
    queries = [];
    auth.runQuery = jest.fn(async (sql, params = []) => {
      queries.push({ sql, params });
      const normalized = sql.replace(/\s+/g, " ").trim();

      if (normalized.startsWith("SELECT id FROM users WHERE access_subject")) {
        return auth.__byPrimarySub?.[params[0]] || null;
      }
      if (
        normalized.startsWith(
          "SELECT user_id AS id FROM user_auth_subjects WHERE subject",
        )
      ) {
        return auth.__bySubject?.[params[0]] || null;
      }
      if (
        normalized.startsWith(
          "SELECT id, access_subject FROM users WHERE email",
        )
      ) {
        return auth.__byEmail?.[params[0]] || null;
      }
      if (normalized.startsWith("INSERT INTO user_auth_subjects")) {
        return { rowCount: 1 };
      }
      if (normalized.startsWith("UPDATE users SET")) {
        return { rowCount: 1 };
      }
      if (normalized.startsWith("INSERT INTO users")) {
        return { rows: [{ id: auth.__newUserId || "user-new" }] };
      }
      throw new Error(`Unexpected query: ${normalized}`);
    });
  });

  afterEach(() => {
    delete process.env.CF_ACCESS_TEAM_DOMAIN;
    delete process.env.CF_ACCESS_AUD;
  });

  it("links a new Access sub for the same email without overwriting access_subject", async () => {
    auth.__byPrimarySub = {};
    auth.__bySubject = {};
    auth.__byEmail = {
      "chris@example.com": {
        id: "user-1",
        access_subject: "otp-sub-original",
      },
    };

    const userId = await auth.resolveUserId("google-sub-new", {
      email: "chris@example.com",
      name: "Chris",
      email_verified: true,
    });

    expect(userId).toBe("user-1");

    const update = queries.find((q) =>
      q.sql.replace(/\s+/g, " ").trim().startsWith("UPDATE users SET"),
    );
    expect(update).toBeDefined();
    // First bind must NOT be the new Access sub — access_subject stays put.
    expect(update.params).not.toContain("google-sub-new");
    expect(update.params[update.params.length - 1]).toBe("user-1");

    const link = queries.find((q) =>
      q.sql.includes("INSERT INTO user_auth_subjects"),
    );
    expect(link).toBeDefined();
    expect(link.params).toEqual(["google-sub-new", "user-1"]);
  });

  it("does not treat a missing email_verified claim as verified before validation", async () => {
    auth.__byPrimarySub = {};
    auth.__bySubject = {};
    auth.__byEmail = {
      "user@example.com": {
        id: "user-1",
        access_subject: "otp-sub-original",
      },
    };

    await expect(
      auth.resolveUserId("attacker-sub", {
        email: "user@example.com",
        name: "Attacker",
      }),
    ).rejects.toThrow(/email not verified/i);

    expect(
      queries.some((q) => q.sql.includes("INSERT INTO user_auth_subjects")),
    ).toBe(false);
  });

  it("links a validated Access token that omits email_verified (#895)", async () => {
    auth.__byPrimarySub = {};
    auth.__bySubject = {};
    auth.__byEmail = {
      "user@example.com": {
        id: "user-1",
        access_subject: "otp-sub-original",
      },
    };
    auth.logSecurityEvent = jest.fn().mockResolvedValue(undefined);
    auth.createOrUpdateSession = jest.fn().mockResolvedValue({
      id: "sess-1",
      is_active: true,
    });
    const identityQuery = auth.runQuery.getMockImplementation();
    auth.runQuery = jest.fn(async (sql, params) => {
      const normalized = sql.replace(/\s+/g, " ").trim();
      if (normalized.includes("is_suspended")) {
        return { is_suspended: false };
      }
      return identityQuery(sql, params);
    });

    const payload = {
      iss: "https://pistisai.cloudflareaccess.com",
      sub: "google-sub-new",
      aud: "test-aud",
      email: "user@example.com",
      type: "app",
      exp: Math.floor(Date.now() / 1000) + 3600,
    };

    const result = await auth.validateToken(
      "token",
      { ip: "127.0.0.1", headers: {} },
      payload,
    );

    expect(result.valid).toBe(true);
    expect(payload.email_verified).toBe(true);
    const link = queries.find((q) =>
      q.sql.includes("INSERT INTO user_auth_subjects"),
    );
    expect(link).toBeDefined();
    expect(link.params).toEqual(["google-sub-new", "user-1"]);
    const update = queries.find((q) =>
      q.sql.replace(/\s+/g, " ").trim().startsWith("UPDATE users SET"),
    );
    expect(update.params).not.toContain("google-sub-new");
  });

  it("still refuses linking when a validated payload sets email_verified false", async () => {
    auth.__byPrimarySub = {};
    auth.__bySubject = {};
    auth.__byEmail = {
      "user@example.com": {
        id: "user-1",
        access_subject: "otp-sub-original",
      },
    };
    auth.logSecurityEvent = jest.fn().mockResolvedValue(undefined);
    auth.createOrUpdateSession = jest.fn();
    const identityQuery = auth.runQuery.getMockImplementation();
    auth.runQuery = jest.fn(async (sql, params) => {
      const normalized = sql.replace(/\s+/g, " ").trim();
      if (normalized.includes("is_suspended")) {
        return { is_suspended: false };
      }
      return identityQuery(sql, params);
    });

    const result = await auth.validateToken(
      "token",
      { ip: "127.0.0.1", headers: {} },
      {
        iss: "https://pistisai.cloudflareaccess.com",
        sub: "attacker-sub",
        aud: "test-aud",
        email: "user@example.com",
        type: "app",
        email_verified: false,
        exp: Math.floor(Date.now() / 1000) + 3600,
      },
    );

    expect(result.valid).toBe(false);
    expect(result.error).toMatch(/email not verified/i);
    expect(auth.createOrUpdateSession).not.toHaveBeenCalled();
    expect(
      queries.some((q) => q.sql.includes("INSERT INTO user_auth_subjects")),
    ).toBe(false);
  });

  it("refuses email-based linking when email_verified is not true", async () => {
    auth.__byPrimarySub = {};
    auth.__bySubject = {};
    auth.__byEmail = {
      "chris@example.com": {
        id: "user-1",
        access_subject: "otp-sub-original",
      },
    };

    await expect(
      auth.resolveUserId("attacker-sub", {
        email: "chris@example.com",
        name: "Attacker",
        email_verified: false,
      }),
    ).rejects.toThrow(/email not verified/i);

    expect(
      queries.some((q) => q.sql.includes("INSERT INTO user_auth_subjects")),
    ).toBe(false);
  });

  it("resolves via user_auth_subjects when primary access_subject differs", async () => {
    auth.__byPrimarySub = {};
    auth.__bySubject = {
      "google-sub-new": { id: "user-1" },
    };
    auth.__byEmail = {};

    const userId = await auth.resolveUserId("google-sub-new", {
      email: "chris@example.com",
    });

    expect(userId).toBe("user-1");
    expect(
      queries.some((q) => q.sql.includes("INSERT INTO users")),
    ).toBe(false);
  });

  it("creates a user and records the first Access subject", async () => {
    auth.__byPrimarySub = {};
    auth.__bySubject = {};
    auth.__byEmail = {};
    auth.__newUserId = "user-created";

    const userId = await auth.resolveUserId("otp-sub-first", {
      email: "new@example.com",
      name: "New",
      email_verified: true,
    });

    expect(userId).toBe("user-created");
    const insert = queries.find((q) =>
      q.sql.replace(/\s+/g, " ").trim().startsWith("INSERT INTO users"),
    );
    expect(insert.params[0]).toBe("otp-sub-first");
    expect(insert.params[1]).toBe("new@example.com");
    const link = queries.find((q) =>
      q.sql.includes("INSERT INTO user_auth_subjects"),
    );
    expect(link.params).toEqual(["otp-sub-first", "user-created"]);
  });
});

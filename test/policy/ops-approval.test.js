import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { describe, expect, it, jest } from "@jest/globals";
import {
  auditRecord,
  buildMessage,
  classify,
  computeDeadline,
  deadlinePassed,
  loadPolicy,
  main,
  notify,
} from "../../scripts/ci/ops_approval.mjs";

const policy = loadPolicy();

describe("ops approval classifier (#1279)", () => {
  it.each([
    ["build-flutter-linux", "routine-build"],
    ["build-flutter-web", "routine-build"],
    ["sdk-floor-bump", "routine-config"],
    ["lint-fix", "routine-config"],
    ["  LINT-FIX ", "routine-config"],
  ])("passes %s without approval", (action, category) => {
    const c = classify(action, policy);
    expect(c.decision).toBe("pre-approved");
    expect(c.category).toBe(category);
  });

  it.each([
    ["deploy-web", "deploy"],
    ["deploy-backend", "deploy"],
    ["backup-cleanup", "data-purge"],
    ["volume-prune", "data-purge"],
    ["purge-anything", "data-purge"],
  ])("requires approval for %s", (action, category) => {
    const c = classify(action, policy);
    expect(c.decision).toBe("approval-required");
    expect(c.category).toBe(category);
  });

  it.each(["rm-rf", "", "   ", undefined, null, 42, "build-flutter-web; deploy", "a".repeat(200)])(
    "denies by default for unlisted or malformed action %p",
    (action) => {
      const c = classify(action, policy);
      expect(c.decision).toBe("approval-required");
      expect(c.category).toBe("unlisted");
    },
  );

  it("lets approval-required win when a pre-approved entry also matches", () => {
    const p = {
      default_decision: "approval-required",
      categories: [
        { id: "a", decision: "pre-approved", actions: ["deploy-docs"] },
        { id: "b", decision: "approval-required", actions: ["deploy-*"] },
      ],
    };
    expect(classify("deploy-docs", p).decision).toBe("approval-required");
  });

  it("policy file keeps the required categories and a 24 h default", () => {
    expect(policy.default_decision).toBe("approval-required");
    expect(policy.default_timeout_hours).toBe(24);
    const dec = Object.fromEntries(policy.categories.map((c) => [c.id, c.decision]));
    expect(dec).toMatchObject({
      "routine-build": "pre-approved",
      "routine-config": "pre-approved",
      deploy: "approval-required",
      "data-purge": "approval-required",
    });
    for (const c of policy.categories) expect(c.examples.length).toBeGreaterThan(0);
  });
});

describe("ops approval notifications", () => {
  const msg = buildMessage({
    requestId: "1-1",
    action: "deploy-web",
    requester: "dev-agent",
    reason: "release",
    runUrl: "https://example.com/run/1",
    deadline: "2030-01-02T00:00:00.000Z",
  });

  it("makes no outbound call when no secret is configured", async () => {
    const fetchImpl = jest.fn();
    const r = await notify(msg, {}, fetchImpl);
    expect(fetchImpl).not.toHaveBeenCalled();
    expect(r.map((x) => x.status)).toEqual(["skipped-not-configured", "skipped-not-configured"]);
  });

  it("does not call Telegram when only the token or only the chat id is set", async () => {
    const fetchImpl = jest.fn();
    await notify(msg, { OPS_APPROVAL_TELEGRAM_BOT_TOKEN: "t" }, fetchImpl);
    await notify(msg, { OPS_APPROVAL_TELEGRAM_CHAT_ID: "c" }, fetchImpl);
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it("calls only the configured channels and records the result", async () => {
    const fetchImpl = jest.fn(async () => ({ ok: true, status: 200 }));
    const r = await notify(
      msg,
      {
        OPS_APPROVAL_SLACK_WEBHOOK: "https://hooks.example.com/x",
        OPS_APPROVAL_TELEGRAM_BOT_TOKEN: "tok",
        OPS_APPROVAL_TELEGRAM_CHAT_ID: "42",
      },
      fetchImpl,
    );
    expect(fetchImpl).toHaveBeenCalledTimes(2);
    expect(fetchImpl.mock.calls[0][0]).toBe("https://hooks.example.com/x");
    expect(fetchImpl.mock.calls[1][0]).toBe("https://api.telegram.org/bottok/sendMessage");
    expect(JSON.parse(fetchImpl.mock.calls[1][1].body)).toMatchObject({ chat_id: "42", text: msg });
    expect(r.map((x) => x.status)).toEqual(["sent", "sent"]);
    expect(JSON.stringify(r)).not.toMatch(/tok|hooks\.example/);
  });

  it("reports a failed send without leaking the secret", async () => {
    const fetchImpl = jest.fn(async () => {
      throw new TypeError("fetch failed https://hooks.example.com/secret");
    });
    const r = await notify(msg, { OPS_APPROVAL_SLACK_WEBHOOK: "https://hooks.example.com/secret" }, fetchImpl);
    expect(r[0]).toEqual({ channel: "slack", status: "failed-TypeError" });
  });
});

describe("ops approval deadline and audit", () => {
  it("defaults to 24 hours and honours an override", () => {
    const now = new Date("2030-01-01T00:00:00.000Z");
    expect(computeDeadline(now, undefined)).toBe("2030-01-02T00:00:00.000Z");
    expect(computeDeadline(now, "abc")).toBe("2030-01-02T00:00:00.000Z");
    expect(computeDeadline(now, "48")).toBe("2030-01-03T00:00:00.000Z");
  });

  it("detects expiry and treats a bad deadline as expired", () => {
    const now = new Date("2030-01-01T12:00:00.000Z");
    expect(deadlinePassed("2030-01-01T11:00:00.000Z", now)).toBe(true);
    expect(deadlinePassed("2030-01-01T13:00:00.000Z", now)).toBe(false);
    expect(deadlinePassed("", now)).toBe(true);
  });

  it("builds an audit record with the required fields", () => {
    const rec = auditRecord(
      { requestId: "9-1", action: "deploy-web", requester: "dev-agent", decision: "approved" },
      new Date("2030-01-01T00:00:00.000Z"),
    );
    expect(rec).toMatchObject({
      ts: "2030-01-01T00:00:00.000Z",
      request_id: "9-1",
      action: "deploy-web",
      requester: "dev-agent",
      decision: "approved",
    });
  });

  it("CLI: classify, notify (no secrets) and audit write outputs, summary and audit lines", async () => {
    const dir = mkdtempSync(join(tmpdir(), "ops-"));
    const files = {
      GITHUB_OUTPUT: join(dir, "out"),
      GITHUB_STEP_SUMMARY: join(dir, "sum"),
      OPS_AUDIT_FILE: join(dir, "audit.jsonl"),
    };
    for (const f of Object.values(files)) writeFileSync(f, "");
    const saved = { ...process.env };
    const log = jest.spyOn(console, "log").mockImplementation(() => {});
    const fetchSpy = jest.spyOn(globalThis, "fetch").mockImplementation(async () => {
      throw new Error("no outbound call expected");
    });
    try {
      Object.assign(process.env, files, {
        OPS_ACTION: "volume-prune",
        OPS_REQUEST_ID: "7-1",
        OPS_REQUESTER: "dev-agent",
        OPS_RUN_URL: "https://example.com/run/7",
      });
      for (const k of [
        "OPS_APPROVAL_SLACK_WEBHOOK",
        "OPS_APPROVAL_TELEGRAM_BOT_TOKEN",
        "OPS_APPROVAL_TELEGRAM_CHAT_ID",
      ]) delete process.env[k];

      expect(await main("classify", process.env)).toBe(0);
      const out = readFileSync(files.GITHUB_OUTPUT, "utf8");
      expect(out).toMatch(/decision=approval-required/);
      expect(out).toMatch(/deadline=\d{4}-/);
      process.env.OPS_DEADLINE = "2030-01-02T00:00:00.000Z";
      expect(await main("notify", process.env)).toBe(0);
      expect(fetchSpy).not.toHaveBeenCalled();
      process.env.OPS_DECISION = "rejected";
      expect(await main("audit", process.env)).toBe(0);

      const lines = readFileSync(files.OPS_AUDIT_FILE, "utf8").trim().split("\n").map((l) => JSON.parse(l));
      expect(lines.map((l) => l.decision)).toEqual(["requested", "rejected"]);
      expect(lines.every((l) => l.action === "volume-prune" && l.requester === "dev-agent")).toBe(true);
      expect(readFileSync(files.GITHUB_STEP_SUMMARY, "utf8")).toMatch(/rejected: action `volume-prune`/);

      process.env.OPS_DEADLINE = "2000-01-01T00:00:00.000Z";
      expect(await main("deadline", process.env)).toBe(1);
    } finally {
      log.mockRestore();
      fetchSpy.mockRestore();
      for (const k of Object.keys(process.env)) if (!(k in saved)) delete process.env[k];
      Object.assign(process.env, saved);
    }
  });

  it("CLI: a pre-approved action is audited and never sends a request", async () => {
    const dir = mkdtempSync(join(tmpdir(), "ops-"));
    const audit = join(dir, "audit.jsonl");
    writeFileSync(audit, "");
    const saved = { ...process.env };
    const log = jest.spyOn(console, "log").mockImplementation(() => {});
    try {
      Object.assign(process.env, { OPS_AUDIT_FILE: audit, OPS_ACTION: "build-flutter-web", OPS_REQUESTER: "dev-agent", OPS_REQUEST_ID: "8-1" });
      delete process.env.GITHUB_OUTPUT;
      await main("classify", process.env);
      const rec = JSON.parse(readFileSync(audit, "utf8").trim());
      expect(rec.decision).toBe("pre-approved");
    } finally {
      log.mockRestore();
      for (const k of Object.keys(process.env)) if (!(k in saved)) delete process.env[k];
      Object.assign(process.env, saved);
    }
  });
});

describe("ops approval workflow wiring", () => {
  const wf = readFileSync(resolve(process.cwd(), ".github/workflows/ops-approval.yml"), "utf8");

  it("gates on the ops-approval environment and reads secrets only from the secrets context", () => {
    expect(wf).toMatch(/environment:\s*ops-approval/);
    expect(wf).toMatch(/workflow_call:/);
    expect(wf).toMatch(/\$\{\{ secrets\.OPS_APPROVAL_SLACK_WEBHOOK \}\}/);
    expect(wf).not.toMatch(/hooks\.slack\.com\/services/);
    expect(wf).not.toMatch(/api\.telegram\.org/);
  });

  it("pins every action to a commit SHA", () => {
    const uses = [...wf.matchAll(/uses:\s*(\S+)@(\S+)/g)];
    expect(uses.length).toBeGreaterThan(0);
    for (const [, , ref] of uses) expect(ref).toMatch(/^[0-9a-f]{40}$/);
  });
});

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "@jest/globals";

// Egress audit (#1347, WP-05). Every host named in shipped code must be in
// docs/governance/legal/egress-register.json, with its purpose, default,
// consent setting and sealed-profile stance. A host that PRIVACY.md does not
// describe must carry an explicit gap_note instead of a silent claim.

const root = resolve(process.cwd());
const read = (rel) => readFileSync(resolve(root, rel), "utf8");
const register = JSON.parse(read("docs/governance/legal/egress-register.json"));

const SCAN_DIRS = ["lib", "services", "web"];
const SCAN_EXT = /\.(dart|js|mjs|cjs|ts|html)$/;
const SKIP =
  /(node_modules|\/dist\/|\/build\/|\.freezed\.dart$|lib\/l10n\/|web\/(privacy|terms)\.html$|(^|\/)(test|tests|__tests__)\/|\.(test|spec)\.|\/examples\/|flutter_service_worker|\.d\.ts$)/;
const URL_HOST = /\b(?:https?|wss?):\/\/([a-z0-9][a-z0-9.-]*\.[a-z]{2,})/gi;

function isIgnored(host) {
  return register.ignore_hosts.some((pattern) =>
    pattern.startsWith("*.")
      ? host.endsWith(pattern.slice(1))
      : host === pattern,
  );
}

function hostsIn(text) {
  return [...text.matchAll(URL_HOST)].map((m) => m[1].toLowerCase());
}

function scanCode() {
  const files = execFileSync("git", ["ls-files", ...SCAN_DIRS], {
    cwd: root,
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
  })
    .split("\n")
    .filter((f) => SCAN_EXT.test(f) && !SKIP.test(f))
    // Generated Dart is skipped except the brand config, which names hosts.
    .filter((f) => !f.endsWith(".g.dart") || f === "lib/brand/active_brand.g.dart");
  const found = new Map();
  for (const file of files) {
    const text = read(file);
    // The brand config names the Access team host without a scheme.
    const bare = [...text.matchAll(/accessTeamDomain:\s*"([a-z0-9.-]+\.[a-z]{2,})"/gi)].map(
      (m) => m[1].toLowerCase(),
    );
    for (const host of [...hostsIn(text), ...bare]) {
      if (isIgnored(host)) continue;
      if (!found.has(host)) found.set(host, new Set());
      found.get(host).add(file);
    }
  }
  return found;
}

const registered = new Map(register.hosts.map((h) => [h.host, h]));

describe("egress register: shape", () => {
  it("has no duplicate hosts and every entry is complete", () => {
    expect(registered.size).toBe(register.hosts.length);
    for (const entry of [...register.hosts, ...register.indirect]) {
      const id = entry.host ?? entry.name;
      expect(["off", "on", "n/a"]).toContain(entry.default);
      for (const key of ["purpose", "consent"]) {
        expect({ id, key, ok: typeof entry[key] === "string" && entry[key] !== "" })
          .toEqual({ id, key, ok: true });
      }
      expect(typeof entry.sealed_allowed).toBe("boolean");
      expect(typeof entry.sealed_enforced_in_code).toBe("boolean");
      expect(Array.isArray(entry.privacy_terms)).toBe(true);
    }
  });

  it("never lists a private or non-product host shape", () => {
    for (const { host } of register.hosts) {
      expect({ host, ipLiteral: /^\d+\.\d+\.\d+\.\d+$/.test(host) }).toEqual({
        host,
        ipLiteral: false,
      });
    }
  });

  it("only claims sealed enforcement where the code enforces it", () => {
    const enforced = register.hosts
      .filter((h) => h.sealed_enforced_in_code)
      .map((h) => h.host)
      .sort();
    // Provider adapters are dropped under sealed by CloudOutboundPolicy.
    expect(enforced).toEqual([
      "api.moonshot.cn",
      "generativelanguage.googleapis.com",
      "open.bigmodel.cn",
    ]);
    const policy = read("lib/services/cloud_outbound_policy.dart");
    expect(policy).toContain("DeploymentProfile.sealed");
    expect(policy).toMatch(/dpaBackedProviders\s*=\s*<String>\{\s*\}/);
  });
});

describe("egress register: code audit", () => {
  const found = scanCode();

  it("fails by name for any host in code that is not registered", () => {
    const missing = [...found.keys()]
      .filter((host) => !registered.has(host))
      .map((host) => `${host} (in ${[...found.get(host)].join(", ")})`);
    expect(missing).toEqual([]);
  });

  it("has no stale register entries", () => {
    const privacyOnly = new Set(
      hostsIn(read("docs/governance/legal/PRIVACY.md")).filter((h) => !isIgnored(h)),
    );
    const stale = register.hosts
      .map((h) => h.host)
      .filter((host) => !found.has(host) && !privacyOnly.has(host));
    expect(stale).toEqual([]);
  });
});

describe("egress register: consistent with privacy text", () => {
  const md = read("docs/governance/legal/PRIVACY.md").toLowerCase();
  const html = read("web/privacy.html").toLowerCase();

  it("every host PRIVACY.md names is registered", () => {
    const missing = hostsIn(md)
      .filter((h) => !isIgnored(h))
      .filter((h) => !registered.has(h));
    expect([...new Set(missing)]).toEqual([]);
  });

  it("documented entries appear in both PRIVACY.md and web/privacy.html", () => {
    const problems = [];
    for (const entry of [...register.hosts, ...register.indirect]) {
      if (entry.privacy_documented === false) continue;
      for (const term of entry.privacy_terms) {
        const t = term.toLowerCase();
        if (!md.includes(t)) problems.push(`${entry.host ?? entry.name}: "${term}" not in PRIVACY.md`);
        if (!html.includes(t)) problems.push(`${entry.host ?? entry.name}: "${term}" not in web/privacy.html`);
      }
      if (entry.privacy_terms.length === 0) {
        problems.push(`${entry.host ?? entry.name}: documented but no privacy_terms`);
      }
    }
    expect(problems).toEqual([]);
  });

  it("every undocumented entry says so with a gap_note", () => {
    const bad = register.hosts
      .filter((h) => h.privacy_documented === false)
      .filter((h) => typeof h.gap_note !== "string" || h.gap_note.length < 10)
      .map((h) => h.host);
    expect(bad).toEqual([]);
  });

  it("no host that is on by default and contacted at run time is undocumented", () => {
    // api.dicebear.com is the known open gap (owner decision needed); the
    // list may only shrink.
    const open = register.hosts
      .filter((h) => h.default === "on" && h.privacy_documented === false)
      .map((h) => h.host);
    expect(open).toEqual(["api.dicebear.com"]);
  });
});

describe("egress register: runtime guard mirror", () => {
  const dart = read("lib/services/egress_guard.dart");
  const guarded = register.hosts.filter((h) => h.runtime_guard === true);

  it("EgressGuard.thirdPartyHosts equals the non-brand runtime_guard entries", () => {
    const block = dart.match(/thirdPartyHosts\s*=\s*<String>\{([^}]*)\}/);
    expect(block).not.toBeNull();
    const inCode = [...block[1].matchAll(/'([^']+)'/g)].map((m) => m[1]).sort();
    const inRegister = guarded
      .filter((h) => h.brand_owned !== true)
      .map((h) => h.host)
      .sort();
    expect(inCode).toEqual(inRegister);
  });

  it("brand-owned entries match the baked brand and are not hardcoded in the guard", () => {
    const brand = read("lib/brand/active_brand.g.dart");
    const field = (name) => brand.match(new RegExp(`${name}:\\s*"([^"]*)"`))?.[1] ?? "";
    const hostOf = (url) => (url ? new URL(url).hostname.toLowerCase() : "");
    const fromBrand = [
      hostOf(field("websiteUrl")),
      hostOf(field("appUrl")),
      hostOf(field("apiBaseUrl")),
      hostOf(field("streamingBaseUrl")),
      field("websiteDomain").toLowerCase(),
      field("accessTeamDomain").toLowerCase(),
    ].filter(Boolean);
    const owned = guarded.filter((h) => h.brand_owned === true).map((h) => h.host);
    expect([...new Set(fromBrand)].sort()).toEqual(owned.sort());
    for (const host of owned) expect(dart).not.toContain(host);
  });
});

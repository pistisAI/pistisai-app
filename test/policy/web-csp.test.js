import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "@jest/globals";

const root = resolve(process.cwd());

function read(rel) {
  return readFileSync(resolve(root, rel), "utf8");
}

function policyFromMeta(html) {
  const match = html.match(
    /http-equiv="Content-Security-Policy"\s+content="([^"]*)"/,
  );
  if (!match) {
    throw new Error("index.html has no Content-Security-Policy meta tag");
  }
  return match[1].replace(/\s+/g, " ").trim().replace(/;$/, "");
}

function policiesFromNginx(conf) {
  return [...conf.matchAll(/add_header\s+Content-Security-Policy\s+"([^"]*)"/g)].map(
    (match) => match[1].replace(/\s+/g, " ").trim().replace(/;$/, ""),
  );
}

describe("Web CSP (fonts removed, Cloudflare insights kept)", () => {
  const index = read("web/index.html");
  const nginx = read("config/nginx/nginx-webapp-internal.conf");
  const privacyMd = read("docs/governance/legal/PRIVACY.md");
  const privacyHtml = read("web/privacy.html");
  const dockerfile = read("Dockerfile.web");
  const metaPolicy = policyFromMeta(index);

  it("does not allow Google Fonts hosts", () => {
    expect(index).not.toMatch(/fonts\.googleapis\.com/);
    expect(index).not.toMatch(/fonts\.gstatic\.com/);
    expect(nginx).not.toMatch(/fonts\.googleapis\.com/);
    expect(nginx).not.toMatch(/fonts\.gstatic\.com/);
  });

  it("keeps the Cloudflare free-tier insights host", () => {
    expect(metaPolicy).toContain("https://static.cloudflareinsights.com");
    expect(privacyMd).toContain("static.cloudflareinsights.com");
    expect(privacyHtml).toContain("static.cloudflareinsights.com");
  });

  it("drops script unsafe-eval and unsafe-inline, and keeps style unsafe-inline and wasm-unsafe-eval", () => {
    const script = metaPolicy.match(/script-src[^;]*/)?.[0] ?? "";
    const style = metaPolicy.match(/style-src[^;]*/)?.[0] ?? "";
    expect(script).not.toContain("'unsafe-eval'");
    expect(script).not.toContain("'unsafe-inline'");
    expect(script).toContain("'wasm-unsafe-eval'");
    expect(style).toContain("'unsafe-inline'");
    expect(style).not.toContain("'unsafe-eval'");
  });

  it("loads the splash script from this origin", () => {
    expect(index).toContain('src="splash.js"');
    expect(index).not.toMatch(/<script(?![^>]*\bsrc=)[^>]*>/);
    expect(read("web/splash.js")).toContain("flutter-first-frame");
  });

  it("uses the same policy in nginx, including locations that set their own headers", () => {
    const policies = policiesFromNginx(nginx);
    expect(policies.length).toBeGreaterThanOrEqual(3);
    for (const policy of policies) {
      expect(policy).toBe(metaPolicy);
    }
  });

  it("builds the web app with --csp so dart2js does not need unsafe-eval", () => {
    expect(dockerfile).toMatch(
      /flutter build web --release --no-web-resources-cdn --csp /,
    );
  });
});

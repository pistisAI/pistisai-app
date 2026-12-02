import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "@jest/globals";

const read = (name) =>
  readFileSync(resolve(process.cwd(), ".github/workflows", name), "utf8");

// Text of one top-level job, from its `  name:` line to the next job.
const job = (wf, name) => {
  const jobs = wf.split(/^jobs:\s*$/m)[1];
  const parts = jobs.split(/^  (?=[A-Za-z0-9_]+:\s*$)/m);
  const found = parts.find((p) => p.startsWith(`${name}:`));
  if (!found) throw new Error(`job ${name} not found`);
  return found;
};

const onBlock = (wf) => wf.split(/^permissions:/m)[0];

// Issue #1340: production is reached only by a version tag, behind the
// GitHub Environment "production".
describe("production deploy workflows (#1340)", () => {
  const cases = [
    { file: "deploy-web.yml", gate: "build_and_push" },
    { file: "deploy-backend.yml", gate: "build_images" },
  ];

  for (const { file, gate } of cases) {
    describe(file, () => {
      const wf = read(file);
      const on = onBlock(wf);

      it("triggers on v* tags and manual dispatch, never on main or workflow_run", () => {
        expect(on).toMatch(/^\s*push:\s*\n\s*tags:\s*\n\s*-\s*"v\*"/m);
        expect(on).toMatch(/^\s*workflow_dispatch:/m);
        expect(on).not.toMatch(/^\s*branches:/m);
        expect(on).not.toMatch(/^\s*workflow_run:/m);
        expect(on).not.toMatch(/^\s*pull_request/m);
        expect(on).not.toMatch(/^\s*schedule:/m);
        // Comments may name main; the trigger block's keys may not.
        const keys = on
          .split("\n")
          .filter((l) => !l.trim().startsWith("#"))
          .join("\n");
        expect(keys).not.toMatch(/\bmain\b/);
      });

      it("refuses a dispatch whose ref is not a tag", () => {
        expect(wf).toMatch(/if: github\.ref_type != 'tag'/);
        expect(wf).not.toMatch(/github\.ref_name [!=]= 'main'/);
      });

      it("checks the tag against the version files", () => {
        expect(wf).toContain("scripts/release/release_version.py resolve");
        expect(wf).toContain('--tag "$REF_NAME"');
      });

      it(`publishes only from ${gate}, which uses the production environment`, () => {
        expect(job(wf, gate)).toMatch(/^\s*environment:\s*production\s*$/m);
        // The Dokploy trigger and the purge cannot run before the gate.
        expect(job(wf, "deploy_dokploy")).toMatch(
          /needs:\s*\[[^\]]*\b(build_and_push|build_images)\b/,
        );
        expect(job(wf, "purge_cache")).toMatch(
          /needs:\s*\[[^\]]*\bdeploy_dokploy\b/,
        );
      });

      it("keeps the full-zone cache purge that fails the deploy", () => {
        const purge = job(wf, "purge_cache");
        expect(purge).toContain("Purge Cloudflare cache (full zone)");
        expect(purge).toContain('"purge_everything":true');
        expect(purge).toContain(
          "CLOUDFLARE_CACHE_PURGE_TOKEN and CF_ZONE_ID must both be set",
        );
        expect(purge).toContain('!= "true"');
        expect(purge).toMatch(/exit 1/);
        expect(job(wf, "deploy_dokploy")).toContain("trigger_dokploy_deploy.sh");
      });

      it("never uses continue-on-error", () => {
        expect(wf).not.toMatch(/continue-on-error/);
      });
    });
  }

  it("no other workflow chains from Web Deploy", () => {
    for (const f of ["build-desktop.yml", "build-mobile.yml", "deploy-backend.yml"]) {
      expect(read(f)).not.toMatch(/workflows:\s*\[\s*"🌐 Web Deploy"/);
    }
  });
});

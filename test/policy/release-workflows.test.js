import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "@jest/globals";

const read = (name) =>
  readFileSync(resolve(process.cwd(), ".github/workflows", name), "utf8");

describe("release workflows (issues #1339, #1341)", () => {
  for (const name of ["build-desktop.yml", "build-mobile.yml"]) {
    it(`${name} builds from v* tags, not from the web deploy`, () => {
      const wf = read(name);
      expect(wf).not.toMatch(/^\s*workflow_run:/m);
      expect(wf).toMatch(/^\s*push:\s*\n\s*tags:\s*\n\s*-\s*"v\*"/m);
      expect(wf).toMatch(/^\s*workflow_dispatch:/m);
      expect(wf).not.toMatch(/github\.run_number/);
    });
  }

  it("the version bump runs only on manual dispatch, not per merge", () => {
    const on = read("auto-version-bump.yml").split(/^permissions:/m)[0];
    expect(on).toMatch(/^\s*workflow_dispatch:/m);
    expect(on).not.toMatch(/^\s*push:/m);
    expect(on).not.toMatch(/^\s*release:/m);
  });
});

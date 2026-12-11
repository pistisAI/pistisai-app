// Regression test for issue #1575: auto-merge-after-review.yml refused to
// merge a PR whose head SHA carried a superseded failing check-run, even
// after a later run of the same check on the same SHA was green. The
// workflow now dedupes check runs by name client-side (latest by
// started_at) instead of relying on the unreliable `?filter=latest` API
// parameter. This test exercises the embedded `decide.py` against a
// scenario matching the bug report (three runs of the same check name on
// one head SHA: one failure followed by two successes), plus the rest of
// `checks_gate()` so a regression in either piece is caught.
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { describe, expect, it } from "@jest/globals";

const workflowPath = resolve(
  process.cwd(),
  ".github/workflows/auto-merge-after-review.yml",
);
const workflow = readFileSync(workflowPath, "utf8");

function extractDecidePy(source) {
  const start = source.indexOf("cat > /tmp/decide.py <<'PY'");
  if (start === -1) throw new Error("decide.py heredoc not found");
  const lineEnd = source.indexOf("\n", start);
  if (lineEnd === -1) throw new Error("decide.py heredoc opener is malformed");
  const bodyStart = lineEnd + 1;
  const end = source.indexOf("\n          PY\n", bodyStart);
  if (end === -1) throw new Error("decide.py heredoc terminator not found");
  // The heredoc body lives inside the YAML run block, so every line is
  // indented to the shell's level. Strip the leading 10 spaces so the
  // extracted module is valid Python at column 0.
  const body = source.slice(bodyStart, end);
  const indent = "          ";
  return body
    .split("\n")
    .map((line) => (line.startsWith(indent) ? line.slice(indent.length) : line))
    .join("\n");
}

describe("auto-merge-after-review.yml (issue #1575)", () => {
  it("fetches every check run on the head SHA, not just the API's latest", () => {
    expect(workflow).not.toMatch(/check-runs\?filter=latest/);
    expect(workflow).toMatch(/check-runs\?per_page=100/);
  });

  it("extracts started_at and id from each check run", () => {
    const jqLine = workflow.match(/\.check_runs\[\][^\n]*\{[^}]*\}/);
    expect(jqLine).not.toBeNull();
    expect(jqLine[0]).toMatch(/started_at/);
    expect(jqLine[0]).toMatch(/id:\s*\.id/);
  });

  it("dedupes check runs by name before judging them", () => {
    expect(workflow).toMatch(/def latest_check_per_name\(/);
    expect(workflow).toMatch(
      /visible_checks\s*=\s*latest_check_per_name\(visible_checks\)/,
    );
  });

  describe("checks_gate() against a superseded failure", () => {
    const decidePy = extractDecidePy(workflow);
    const dir = mkdtempSync(join(tmpdir(), "auto-merge-1575-"));
    const scriptPath = join(dir, "decide.py");

    function runScenario({ checks, workflowRuns = [] }) {
      writeFileSync(
        join(dir, "checks.jsonl"),
        checks.map((c) => JSON.stringify(c)).join("\n") + "\n",
      );
      writeFileSync(
        join(dir, "workflow-runs.jsonl"),
        workflowRuns.map((r) => JSON.stringify(r)).join("\n") + "\n",
      );
      writeFileSync(join(dir, "own-run-ids.txt"), "111111\n");
      writeFileSync(scriptPath, decidePy);
      const result = spawnSync("python3", [scriptPath, "checks-gate"], {
        env: {
          ...process.env,
          CHECKS_FILE: join(dir, "checks.jsonl"),
          WORKFLOW_RUNS_FILE: join(dir, "workflow-runs.jsonl"),
          OWN_RUN_IDS_FILE: join(dir, "own-run-ids.txt"),
          WORKFLOW_FILE: "auto-merge-after-review.yml",
          OWN_CHECK_NAME: "Auto-merge after review",
        },
        encoding: "utf8",
      });
      if (result.status !== 0) {
        throw new Error(
          `python3 exited ${result.status}\nstdout=${result.stdout}\nstderr=${result.stderr}`,
        );
      }
      const [decision, code, ...rest] = result.stdout.trim().split(" ");
      return { decision, code, message: rest.join(" ") };
    }

    // The bug scenario from issue #1575: three runs of the conventional PR
    // title check on the same head SHA. The first failed (the title was
    // wrong), the PR was retitled, and the next two runs were green. With
    // the fix, only the latest run per name counts; the superseded failure
    // is dropped and the gate returns "passed".
    it("treats a superseded failure as green when a later run succeeded", () => {
      const out = runScenario({
        checks: [
          {
            id: 149916192267,
            name: "Conventional PR title",
            status: "completed",
            conclusion: "failure",
            started_at: "2026-12-11T10:38:20Z",
          },
          {
            id: 149916391110,
            name: "Conventional PR title",
            status: "completed",
            conclusion: "success",
            started_at: "2026-12-11T10:38:42Z",
          },
          {
            id: 150005905218,
            name: "Conventional PR title",
            status: "completed",
            conclusion: "success",
            started_at: "2026-12-11T13:24:04Z",
          },
        ],
      });
      expect(out.decision).toBe("passed");
      expect(out.code).toBe("green");
    });

    // A newer in-progress run must still wait, even when an older run of
    // the same check already succeeded. We cannot read the conclusion of
    // the rerun before it lands.
    it("treats a rerun that is still in progress as pending", () => {
      const out = runScenario({
        checks: [
          {
            id: 149916192267,
            name: "Conventional PR title",
            status: "completed",
            conclusion: "success",
            started_at: "2026-12-11T10:38:20Z",
          },
          {
            id: 150005905218,
            name: "Conventional PR title",
            status: "in_progress",
            conclusion: null,
            started_at: "2026-12-11T13:24:04Z",
          },
        ],
      });
      expect(out.decision).toBe("pending");
      expect(out.code).toBe("in_progress");
    });

    // A failure on the latest run is still a hard failure. The dedup
    // cannot mask a regression; it only suppresses superseded runs.
    it("still fails the gate when the latest run of a check has failed", () => {
      const out = runScenario({
        checks: [
          {
            id: 149916192267,
            name: "Conventional PR title",
            status: "completed",
            conclusion: "success",
            started_at: "2026-12-11T10:38:20Z",
          },
          {
            id: 150005905218,
            name: "Conventional PR title",
            status: "completed",
            conclusion: "failure",
            started_at: "2026-12-11T13:24:04Z",
          },
        ],
      });
      expect(out.decision).toBe("failed");
      expect(out.code).toBe("not_green");
      expect(out.message).toMatch(/Conventional PR title concluded failure/);
    });

    // No check-runs and no workflow runs is "none": nothing has reported,
    // and the caller is expected to wait or fall through to the grace
    // timer.
    it("returns none when nothing has reported yet", () => {
      const out = runScenario({ checks: [], workflowRuns: [] });
      expect(out.decision).toBe("none");
      expect(out.code).toBe("unchecked");
    });
  });
});

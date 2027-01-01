#!/usr/bin/env bash
# Tier B release-gate verifier.
#
# The release may not be tagged (or, equivalently, the GitHub release may not
# be published) until the five Tier B workflows are green on the tag's
# commit. Tier B is intentionally off every-PR CI and lives on nightly +
# release-tag triggers only; see .github/workflows/{clean-install.yml,
# desktop-e2e.yml, visual-regression-device.yml, acceptance-real-hermes.yml}
# and docs/development/release/RELEASE_WORKFLOW.md.
#
# Usage:
#   verify_tier_b.sh <commit-sha> [--repo OWNER/NAME]
#
# Exit codes:
#   0  - all five Tier B workflows are green on the commit (status: success).
#   1  - usage / argument error.
#   2  - one or more Tier B workflows are not green (missing, in progress,
#        failed, or cancelled).
#
# The verifier reads each workflow's runs for the commit with `gh run list
# --commit <sha> --workflow <file>`, expects at least one run, and expects
# every run on that commit to be completed with conclusion success. A
# workflow_dispatch can be queued manually while the tag push is in flight;
# this script will not proceed until the requested run reports success.
#
# The five include the Q95 full Flutter suite (#1639): a red or missing full
# suite now blocks the release too, not just the older Tier B legs. And the
# clean-install leg (#1638): the published desktop artifact installed on a
# clean Linux runner and proven to reach chat, and on a clean Windows runner
# and proven to launch.

set -euo pipefail

# The five Tier B workflows. The display name is what we print; the file
# name is what `gh run list --workflow` matches. Keep this list in one place
# so docs and tooling stay in sync. The first entry is the Q95 full-suite
# gate (#1639): one job that runs every Flutter test under test/.
TIER_B_WORKFLOWS=(
    "full-suite.yml|Full Flutter suite (Q95 gate)"
    "desktop-e2e.yml|Desktop E2E (J6)"
    "visual-regression-device.yml|Visual Regression (device, Tier B)"
    "acceptance-real-hermes.yml|Acceptance (real Hermes)"
    "clean-install.yml|Clean install (Q95 gate)"
)

# Capped wait: 60 minutes. The full suite is the slowest new leg (~30 min
# cold-cache on a fresh runner, 60-minute job timeout); desktop-e2e ~25 min
# cold; visual-regression-device ~25 min; acceptance-real-hermes up to 60.
# Once any one of them reports a final conclusion we stop; the cap is only
# the "nothing has reported yet" backstop. Both knobs are env-overridable so
# the script can be exercised quickly in tests (the release caller does not
# override them).
POLL_INTERVAL_SECONDS=${POLL_INTERVAL_SECONDS:-30}
MAX_POLLS=${MAX_POLLS:-120}                # default 120 * 30 s = 60 min

REPO_FLAG=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --repo)
            REPO_FLAG="--repo $2"
            shift 2
            ;;
        -h|--help)
            cat <<'USAGE'
Usage: verify_tier_b.sh <commit-sha> [--repo OWNER/NAME]

Exit codes:
  0  - all five Tier B workflows are green on the commit (status: success).
  1  - usage / argument error.
  2  - one or more Tier B workflows are not green (missing, in progress,
      failed, or cancelled).
USAGE
            exit 0
            ;;
        -*)
            echo "::error::unknown option: $1" >&2
            exit 1
            ;;
        *)
            if [[ -n "${COMMIT_SHA:-}" ]]; then
                echo "::error::commit SHA given twice: $COMMIT_SHA and $1" >&2
                exit 1
            fi
            COMMIT_SHA="$1"
            shift
            ;;
    esac
done

if [[ -z "${COMMIT_SHA:-}" ]]; then
    echo "::error::usage: $0 <commit-sha> [--repo OWNER/NAME]" >&2
    exit 1
fi

if ! command -v gh >/dev/null 2>&1; then
    echo "::error::gh CLI is required (https://cli.github.com)" >&2
    exit 1
fi
if ! gh auth status >/dev/null 2>&1; then
    echo "::error::gh is not authenticated; run 'gh auth login' first" >&2
    exit 1
fi

# Reject anything that does not look like a 7-40 char hex SHA. gh's --commit
# filter takes anything, but we want the script to refuse malformed input
# before the API does, and a mis-typed ref here silently matches the wrong
# commit's history.
if ! [[ "$COMMIT_SHA" =~ ^[0-9a-f]{7,40}$ ]]; then
    echo "::error::$COMMIT_SHA is not a 7-40 char hex SHA" >&2
    exit 1
fi

print_red()   { printf '\033[0;31m%s\033[0m\n' "$*"; }
print_green() { printf '\033[0;32m%s\033[0m\n' "$*"; }
print_blue()  { printf '\033[0;34m%s\033[0m\n' "$*"; }

# Returns 0 if all runs of `wf_file` on `COMMIT_SHA` are completed with
# conclusion success. Returns 2 if a run finished with any other conclusion
# (a red that must fail the release now, not after the full poll cap), and 3
# if nothing has finished yet (no run, or still in progress). Prints one
# summary line per call. The output of
# `gh run list --json status,conclusion,displayTitle,name` is a JSON array;
# jq reduces it to one line per run, and we look for any non-success row.
check_workflow_green() {
    local wf_file="$1" wf_label="$2"
    local json
    if ! json=$(gh run list $REPO_FLAG \
                  --workflow "$wf_file" \
                  --commit "$COMMIT_SHA" \
                  --limit 20 \
                  --json status,conclusion,displayTitle,name,event 2>&1); then
        echo "::error::$wf_label: gh run list failed: $json" >&2
        return 3
    fi
    # A `workflow_dispatch` run proves nothing about the committed tree: the
    # visual-regression-device workflow regenerates goldens when dispatched with
    # update_goldens=true, so a green dispatch can sit next to a red tag run and
    # still satisfy a naive check (observed on v1.6.45+765). Only runs GitHub
    # itself started on this commit count.
    local counted
    counted=$(printf '%s' "$json" | jq '[.[] | select(.event != "workflow_dispatch")]')
    local total
    total=$(printf '%s' "$counted" | jq 'length')
    if [[ "$total" == "0" ]]; then
        echo "$wf_label: no push/schedule run on $COMMIT_SHA (dispatch runs do not count)"
        return 3
    fi
    # Render one line per run so the operator can see exactly what finished
    # and what is still pending. "in_progress"/"queued"/"waiting" rows count
    # as not-green; only "completed" + "success" is green.
    printf '%s\n' "$json" | jq -r \
        '.[] | "  \(.displayTitle) [status=\(.status) conclusion=\(.conclusion // "-")]"' \
        | sed "s|^|  [$wf_label] |"
    local bad
    bad=$(printf '%s' "$counted" | jq -r \
        '.[] | select((.status != "completed") or (.conclusion != "success")) | .displayTitle' \
        | wc -l | tr -d ' ')
    if [[ "$bad" != "0" ]]; then
        echo "$wf_label: $bad run(s) on $COMMIT_SHA are not green"
        return 2
    fi
    print_green "$wf_label: green on $COMMIT_SHA"
    return 0
}

print_blue "Verifying Tier B workflows on $COMMIT_SHA"
print_blue "Repo: ${REPO_FLAG:-current (gh default)}"

overall=0
remaining=("${TIER_B_WORKFLOWS[@]}")
red=()
for attempt in $(seq 1 "$MAX_POLLS"); do
    still_pending=()
    for entry in "${remaining[@]}"; do
        wf_file="${entry%%|*}"
        wf_label="${entry#*|}"
        if check_workflow_green "$wf_file" "$wf_label"; then
            :
        else
            rc=$?
            if [[ "$rc" -eq 2 ]]; then
                # A finished non-success run is final: fail now instead of
                # burning the poll cap on a known-red gate.
                red+=("$entry")
            else
                still_pending+=("$entry")
            fi
        fi
    done
    if [[ ${#red[@]} -gt 0 ]]; then
        print_red "Tier B release gate FAILED for $COMMIT_SHA: ${red[*]%%|*} reported a finished non-success run."
        overall=2
        break
    fi
    remaining=("${still_pending[@]}")
    if [[ ${#remaining[@]} -eq 0 ]]; then
        print_green "All Tier B workflows green on $COMMIT_SHA"
        overall=0
        break
    fi
    if [[ "$attempt" -eq "$MAX_POLLS" ]]; then
        print_red "Timed out after $MAX_POLLS polls; not green: ${remaining[*]%%|*}"
        overall=2
        break
    fi
    echo "Poll $attempt/$MAX_POLLS: ${#remaining[@]} workflow(s) still pending; sleeping ${POLL_INTERVAL_SECONDS}s"
    sleep "$POLL_INTERVAL_SECONDS"
done

if [[ "$overall" -ne 0 ]]; then
    echo
    print_red "Tier B release gate FAILED for $COMMIT_SHA"
    print_red "Inspect with:"
    for entry in "${TIER_B_WORKFLOWS[@]}"; do
        wf_file="${entry%%|*}"
        printf '  gh run list --commit %s --workflow %s\n' "$COMMIT_SHA" "$wf_file"
    done
    exit 2
fi

exit 0

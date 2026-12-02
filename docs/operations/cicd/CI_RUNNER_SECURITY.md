# CI Runner Security

This document describes the security posture of Pistisai's CI infrastructure, including runner isolation and secret handling.

## Current Configuration

Pistisai uses **GitHub-hosted runners** for all CI jobs (`ubuntu-24.04` for Linux jobs, `macos-15` for the iOS/macOS builds and `windows-latest` / `windows-2022` for the Windows builds). This is intentional and provides inherent security isolation:

- **Fresh environment per job**: Each GitHub-hosted runner is a clean VM instantiated for the job lifetime
- **Ephemeral state**: No residual data persists between jobs on the same runner label
- **GitHub-managed isolation**: GitHub handles the underlying infrastructure security

### Why Not Self-Hosted Runners?

Self-hosted runners require manual maintenance of:
- Runner binaries and dependencies
- Operating system patches
- Container runtime security
- Secret hygiene (runner registration tokens, host-level credentials)

GitHub-hosted runners eliminate these concerns by design. Each job runs on a fresh VM, and GitHub handles infrastructure security.

## Security Controls

### Runner Isolation

| Control | GitHub-Hosted | Self-Hosted (if used) |
|---------|---------------|----------------------|
| Per-job isolation | Fresh VM per job | One pod/VM per job (ARC scale sets) |
| Kernel isolation | N/A (VM isolation) | seccomp, gVisor, capability drops |
| Network isolation | Limited by GitHub | Kubernetes namespace isolation |
| Egress control | Limited by GitHub | Custom network policies |

### Secret Handling

**Critical rule: a secret reaches only the step that declares it, and never appears in a log.**

- CI secrets are injected at runtime as environment variables of the step that declares them (for example `SENTRY_DSN` in `build-mobile.yml`, `ACCEPTANCE_MODEL_API_KEY` in `acceptance-real-hermes.yml`)
- GitHub masks a secret's value in job logs; the value itself is still in the step's environment, so no step may dump `env`, echo a secret, or pass it to a child process that logs it
- No secrets are stored in the repository (including `.env.example` placeholders)
- No host-level secrets are present on GitHub-hosted runners; the runner is a fresh VM, and nothing from one job survives into the next

## Documentation in Ops Runbook

The following should be documented in the ops runbook:

1. **Runner selection criteria** - When to use hosted vs self-hosted
2. **Secret injection process** - How GitHub injects secrets
3. **Runner lifecycle** - How runners are provisioned and decommissioned
4. **Incident response** - What to do if a runner compromise is suspected

## Future Considerations

If self-hosted runners are introduced:

1. **Actions Runner Controller (ARC)** - Recommended for Kubernetes-based isolation
2. **Runner groups** - Scope runners to specific repositories or branches
3. **Ephemeral mode** - One runner per job, destroyed after completion
4. **Kernel hardening** - seccomp profiles, gVisor runtime, capability drops
5. **Network policies** - Restrict egress and prevent lateral movement

## References

- [GitHub Actions Runner Controller](https://github.com/actions/actions-runner-controller)
- [Hardening Self-Hosted CI Runners](https://dev.to/florient_4262fab5463a691/hardening-self-hosted-ci-runners-isolation-ephemerality-and-token-theft-in-pipelines-11in)
- [GitHub Actions Security Hardening](https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions)

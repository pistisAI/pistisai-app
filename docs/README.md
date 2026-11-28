# Pistisai Documentation

This is the documentation hub for the Pistisai stack in this repository. Product description: [README](../README.md). Prefer linking here from new docs instead of adding another top-level index.

For project-wide agent instructions, see [AGENTS.md](../AGENTS.md).

## Start Here

| Audience | Document |
| --- | --- |
| Users | [User Guide](user-guide/USER_GUIDE.md) |
| New developers | [Developer Onboarding](development/DEVELOPER_ONBOARDING.md) |
| Contributors | [Contributing Guide](../CONTRIBUTING.md) |
| Build/release work | [Building Guide](development/BUILDING_GUIDE.md) |
| Tests | [Comprehensive Testing Guide](development/testing/COMPREHENSIVE_TESTING_GUIDE.md) |
| Architecture | [System Architecture](architecture/SYSTEM_ARCHITECTURE.md) |
| Deployment | [Deployment Index](deployment/README.md) |

## Current Architecture

- [System Architecture](architecture/SYSTEM_ARCHITECTURE.md)
- [Agent Runtime Contract](architecture/AGENT_RUNTIME_CONTRACT.md)
- [Secure Device Mesh](architecture/SECURE_DEVICE_MESH.md)
- [Avatar System](architecture/AVATAR_SYSTEM.md)
- [Desktop Control](architecture/DESKTOP_CONTROL.md)
- [Vision System](architecture/VISION_SYSTEM.md)
- [Tunnel System](archive/historical-reports/architecture/TUNNEL_SYSTEM.md) - legacy/fallback tunnel reference
- [Service Lifecycle](architecture/service_lifecycle.md)

## Development

- [Developer Onboarding](development/DEVELOPER_ONBOARDING.md)
- [Contributing Guide](../CONTRIBUTING.md)
- [Archived Development Workflow (historical reference only)](archive/historical-reports/development/DEVELOPMENT_WORKFLOW.md)
- [Building Guide](development/BUILDING_GUIDE.md)
- [Build Scripts](development/BUILD_SCRIPTS.md)
- [Testing Guide](development/testing/COMPREHENSIVE_TESTING_GUIDE.md)
- [Documentation Style Guide](development/DOCUMENTATION_STYLE_GUIDE.md)

## API And Backend

- [API Index](api/README.md)
- [Admin API](api/ADMIN_API.md)
- [Tunnel Client API](api/TUNNEL_CLIENT_API.md) - legacy/fallback tunnel reference
- [Tunnel Server API](api/TUNNEL_SERVER_API.md) - legacy/fallback tunnel reference
- [Backend Database](backend/database/README.md)
- [Backend Services](backend/services/README.md)
- [Streaming Proxy Deployment](backend/streaming-proxy/DEPLOYMENT.md) - legacy/fallback proxy service

## Deployment And Operations

- [Deployment Index](deployment/README.md)
- [Dokploy](deployment/DOKPLOY.md) — hosted web and API
- [Self Hosting](deployment/SELF_HOSTING.md)
- [Docker Deployment](deployment/DOCKER_DEPLOYMENT.md)
- [Complete Deployment Workflow](deployment/DEPLOYMENT_OVERVIEW.md)
- [Operations Index](operations/README.md)
- [Web Deploy](operations/cicd/WEB_DEPLOY.md)
- [CI/CD Quick Reference](operations/cicd/CI_CD_QUICK_REFERENCE.md)
- [Security Policy](governance/security/SECURITY.md)
- [Secrets Management](deployment/SECRETS_MANAGEMENT.md)

## User Guides

- [Setup Guide](user-guide/SETUP_GUIDE.md)
- [User Guide](user-guide/USER_GUIDE.md)
- [Features Guide](user-guide/FEATURES_GUIDE.md)
- [Troubleshooting](user-guide/TROUBLESHOOTING.md)

## Archived Reports

Completed point-in-time implementation and status reports are preserved in [docs/archive/historical-reports/](archive/historical-reports/README.md) (issue #823, part of #812). They are kept for provenance, not maintained; use the live docs above for current behavior. Two reports from the #823 list were kept live after review: [Validation Testing Guide](deployment/VALIDATION_TESTING_GUIDE.md) and [Tunnel Rollback Procedures](deployment/TUNNEL_ROLLBACK_PROCEDURES.md).

## Maintenance Rules

- Keep this file as the single navigation source.
- Keep [DOCUMENTATION_INDEX.md](DOCUMENTATION_INDEX.md) as a compatibility redirect only.
- Run `npm run docs:links` before changing canonical docs.
- Use `npm run docs:links:all` for a full-tree link check.

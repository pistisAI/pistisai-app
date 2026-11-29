# Architecture Documentation

This directory contains current architecture references for Pistisai.

## Canonical Architecture

- [System Architecture](SYSTEM_ARCHITECTURE.md)
- [Desktop-as-Hub Topology](SYSTEM_ARCHITECTURE.md#desktop-as-hub-topology) — primary desktop is the device/client hub for web, mobile, and secondary desktops; Hermes stays the messaging-platform hub (issue #492)
- [Agent Runtime Contract](AGENT_RUNTIME_CONTRACT.md)
- [Hermes Runtime Contract](HERMES_RUNTIME_CONTRACT.md) — what upstream Hermes supports for cancel, pre-tool approval, attachments and per-turn model, with proposed `HarnessCapabilities` flags (issue #1184)
- [OpenClaw Footprint Audit](OPENCLAW_FOOTPRINT_AUDIT.md) — what OpenClaw code remains and how to keep Hermes the primary harness (issue #1042)
- [Secure Device Mesh](SECURE_DEVICE_MESH.md)
- [Service Lifecycle](service_lifecycle.md)
- [Avatar System](AVATAR_SYSTEM.md)
- [Desktop Control](DESKTOP_CONTROL.md)
- [Vision System](VISION_SYSTEM.md)
- [Professional Profile Boundary](PROFESSIONAL_PROFILE_BOUNDARY.md) — generic preparation in core, licensed-professional acts only in planned gated profiles (issue #1129)
- [Deployment Profiles](DEPLOYMENT_PROFILES.md) — personal (default) and sealed profile, DPA-backed cloud allowlist, local model readiness (issue #1128)
- [Bookkeeping CSV Export](BOOKKEEPING_CSV_EXPORT.md) — drafts-only CSV with GST/QST as the universal fallback (issue #1125)
- [Bookkeeping capture](BOOKKEEPING_CAPTURE.md) — receipts and bank CSV into reviewed drafts, local only (issue #1190)
- [Tunnel System](../archive/historical-reports/architecture/TUNNEL_SYSTEM.md)

## Platform Architecture

- [Unified Flutter Native System Tray](UNIFIED_FLUTTER_NATIVE_SYSTEM_TRAY.md)
- [Frontend Accessibility Guide](frontend/ACCESSIBILITY_GUIDE.md)
- [Frontend Configuration UI Guide](frontend/CONFIGURATION_UI_GUIDE.md)
- [Platform Adapter](services/PLATFORM_ADAPTER.md)

## Related Documentation

- [Documentation Hub](../README.md)
- [API Index](../api/README.md)
- [Development Workflow](../archive/historical-reports/development/DEVELOPMENT_WORKFLOW.md)
- [Operations Index](../operations/README.md)

## Maintenance

Architecture docs should describe implemented code paths and explicitly mark planned work. Do not link to removed design documents or rely on uppercase directory names; this tree uses lowercase directories.

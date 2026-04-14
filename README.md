# PulsarOS

PulsarOS is a single Linux distribution family built on a common core, shipping four role-based editions:

| Edition | Target | Filesystem |
|---------|--------|------------|
| **Edge** | IoT, gateway, kiosk, ARM devices | Immutable |
| **Node** | Kubernetes node, container host | Immutable |
| **Server** | Enterprise server, VM, bare metal | Mutable (atomic in future) |
| **Studio** | Developer workstation, desktop | Mutable / hybrid |

## Design Principles

1. Single family — one brand, one common base, multiple editions
2. Profile-driven — behavior defined by role profile, not just package lists
3. Image-first for Edge and Node — immutable, rollback-capable
4. Curated package base for Server and Studio
5. Deterministic, reproducible builds
6. Signed everything — packages, repos, images, release metadata
7. Rollback by design — update failures always have a recovery path
8. Hardware-aware — x86_64 and arm64 as first-class architectures
9. Layered architecture — base → profile → hardware → overlay
10. LFS stays in labs — not a production base

## Repository Layout

```
pulsaros/
  docs/           Architecture docs, ADRs, security specs, release specs
  build/          Build scripts, CI pipelines, signing hooks
  platform/       Shared base layer components
  profiles/       Per-edition profile manifests and role definitions
  hardware/       Hardware overlay configurations per platform
  packages/       PulsarOS-owned packages (CLI, update agent, installer, etc.)
  images/         Output image definitions and artifacts
  repos/          Package channel definitions, repo metadata, signing keys
  sdk/            Tools, templates, and JSON schemas for contributors
  tests/          Smoke, boot, install, update, rollback, and security tests
  labs/           Experimental: LFS, Yocto, PoC work — NOT production base
```

## Quick Start

> Full build tooling is in development. See [build/scripts/](build/scripts/) for entry points.

```bash
# Validate a manifest
./build/scripts/validate-manifest.sh profiles/server/manifest.yaml

# Build an image (stub — see TODO markers inside)
./build/scripts/build-image.sh --profile server --arch x86_64 --format iso

# Sign artifacts
./build/scripts/sign-artifacts.sh --artifact dist/server-x86_64.iso
```

## Editions

- [Edge profile](profiles/edge/manifest.yaml)
- [Node profile](profiles/node/manifest.yaml)
- [Server profile](profiles/server/manifest.yaml)
- [Studio profile](profiles/studio/manifest.yaml)

## Documentation

| Document | Purpose |
|----------|---------|
| [Architecture Overview](docs/architecture/repo-skeleton-v1.md) | Annotated repo structure |
| [ADR Pack v2](docs/adr/ADR-PACK-v2.md) | All architecture decision records |
| [Schema Spec](docs/architecture/schema-spec.md) | Manifest and schema definitions |
| [Build Pipeline Spec](docs/release/build-pipeline-spec.md) | CI/CD and artifact pipeline |
| [Installer Spec](docs/architecture/installer-spec.md) | Install modes and first-boot |
| [Release Engineering Spec](docs/release/release-engineering-spec.md) | Channels, versioning, lifecycle |
| [Security Baseline Spec](docs/security/security-baseline-spec.md) | Signing, hardening, SBOM |

## Version Format

`YY.MM` (e.g., `26.10`, `27.04`)
LTS releases: `YY.MM-LTS` (e.g., `28.04-LTS`)

## Channels

`dev` → `beta` → `stable` → `lts`

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

# PulsarOS — Repository Skeleton v1

This document describes every directory in the PulsarOS repository: its purpose, what it contains, who owns it, and what naming conventions apply.

---

## Top-Level Layout

```
pulsaros/
├── README.md
├── CONTRIBUTING.md
├── .gitignore
├── docs/
├── build/
├── platform/
├── profiles/
├── hardware/
├── packages/
├── images/
├── repos/
├── sdk/
├── tests/
└── labs/
```

---

## `docs/` — Documentation

All human-readable documentation. Subdivided by audience and type.

```
docs/
├── architecture/     System design and structural specs
├── adr/              Architecture Decision Records
├── security/         Security policies, hardening guides, key management
├── release/          Release processes, channel policies, artifact lifecycle
└── operations/       Runbooks, incident response, upgrade procedures
```

### `docs/architecture/`

| File | Purpose |
|------|---------|
| `repo-skeleton-v1.md` | This file — annotated directory structure |
| `schema-spec.md` | Manifest and JSON Schema field reference |
| `installer-spec.md` | Installer modes, firstboot, provisioning seeds |

**Ownership:** Architecture team. Changes require ADR or architecture review.

### `docs/adr/`

| File | Purpose |
|------|---------|
| `ADR-PACK-v2.md` | All architecture decision records in one document |

**Convention:** All ADRs live in the pack document. New ADRs are appended with the next sequential number. Status field is kept current as decisions evolve.

### `docs/security/`

| File | Purpose |
|------|---------|
| `security-baseline-spec.md` | Signing model, key hierarchy, hardening profiles, SBOM, CVE response |

**Ownership:** Security team. Changes must be reviewed by at least two security team members.

### `docs/release/`

| File | Purpose |
|------|---------|
| `build-pipeline-spec.md` | CI/CD stage definitions, artifact matrix, promotion gates |
| `release-engineering-spec.md` | Version format, channel lifecycle, mirror strategy, EOL policy |

**Ownership:** Release engineering team.

### `docs/operations/`

Runbooks and operational procedures. Initially empty; populated as the system matures.

---

## `build/` — Build System

All tooling to go from manifests → tested → signed → published artifacts.

```
build/
├── scripts/          Shell entry points invoked by CI and developers
├── pipelines/        CI/CD pipeline definition files (GitHub Actions / GitLab CI)
├── images/           Intermediate image composition artifacts (gitignored outputs)
└── signing/          Signing configuration and hook scripts
```

### `build/scripts/`

| Script | Purpose |
|--------|---------|
| `build-image.sh` | Main entry point. Reads a manifest, resolves profile + hardware overlays, invokes composition tooling, produces output artifacts. |
| `sign-artifacts.sh` | Signs packages, image files, and SBOMs. Calls `cosign` and `minisign`. |
| `validate-manifest.sh` | Validates a YAML manifest against the appropriate JSON Schema. |

**Convention:** Scripts are POSIX shell (`#!/bin/sh`), `set -euo pipefail`, no inline logic — they dispatch to tools. All parameterized via flags, no hardcoded paths.

### `build/pipelines/`

CI pipeline definition files. Must be runnable both in GitHub Actions and (eventually) GitLab CI. Each pipeline step calls a script from `build/scripts/`, not inline shell.

### `build/signing/`

Signing hook scripts and configuration (key aliases, timestamp server URLs). **Never** commit private keys here. Private keys live in CI secrets or HSM.

---

## `platform/` — Shared Base Layer

Components shared by all editions. Everything here is edition-agnostic.

```
platform/
├── base/       Base filesystem layout, common package list, core units
├── security/   Shared security policy files, PAM config, audit rules baseline
├── branding/   PulsarOS branding assets (logos, wallpapers, boot splash)
└── common/     Shared utilities and helper scripts used by multiple subsystems
```

**Ownership:** Core platform team. Changes here affect all four editions; require full regression test pass.

---

## `profiles/` — Edition Profile Definitions

Each edition has a subdirectory with its manifest and supporting files. Role definitions live alongside profiles.

```
profiles/
├── edge/
│   └── manifest.yaml          Edge edition image manifest
├── node/
│   └── manifest.yaml          Node edition image manifest
├── server/
│   └── manifest.yaml          Server edition image manifest
├── studio/
│   └── manifest.yaml          Studio edition image manifest
└── roles/
    ├── database.yaml           Database server role
    ├── storage.yaml            Storage server role
    ├── virtualization.yaml     KVM/libvirt hypervisor role
    ├── kiosk.yaml              Kiosk lockdown role (Edge compatible)
    ├── gateway.yaml            Network gateway role (Edge/Server)
    └── devworkstation.yaml     Developer tools role (Studio extension)
```

**Naming convention:** `{edition}-{variant}-{arch}` in the `name` field inside the manifest. File name is always `manifest.yaml`.

**Validation:** Every manifest must pass `build/scripts/validate-manifest.sh` before merge.

---

## `hardware/` — Hardware Overlay Configurations

Platform-specific kernel configs, device tree overlays, firmware references, and boot loader configurations.

```
hardware/
├── x86_64/
│   ├── kernel.config            Kernel config overlay for generic x86_64
│   └── kernel-desktop.config    Kernel config overlay for Studio (more drivers)
├── arm64/
│   └── kernel.config            Kernel config overlay for generic arm64
├── rpi/
│   ├── kernel.config            Raspberry Pi specific kernel config
│   └── dtb-overlays/            Device tree overlay files
├── vmware/
│   └── kernel.config            VMware tools and paravirt drivers
└── generic-cloud/
    └── kernel.config            Cloud provider paravirt drivers (virtio, etc.)
```

**Convention:** Hardware overlays are applied on top of the base kernel config. They only set deltas — they do not replace the full config.

---

## `packages/` — PulsarOS-Owned Packages

Packages developed and maintained by PulsarOS. Each package is a self-contained directory with its own build definition.

```
packages/
├── pulsar-cli/          User-facing CLI façade (pulsar search/install/update/rollback/etc.)
├── pulsar-update-agent/ Background daemon for image and package update delivery
├── pulsar-installer/    Guided/unattended/recovery installer
├── pulsar-firstboot/    First-boot provisioning service (seed parsing, task execution)
├── pulsar-recovery/     Recovery tools: factory reset, partition repair, rescue shell
└── pulsar-policy-agent/ Runtime policy enforcement (AppArmor profiles, sysctl guards)
```

**Each package directory contains:**
- `README.md` — package description, build instructions
- Package build definition (spec file, PKGBUILD, or similar)
- Source code (for packages developed in-house)
- Unit test suite

---

## `images/` — Image Output Definitions and Artifacts

Stores final image artifacts (gitignored) and image-level configuration that does not belong in profiles.

```
images/
├── iso/      ISO image outputs and ISO-specific preseed/boot config
├── raw/      Raw disk image outputs (for SD card, bare metal flash)
├── qcow2/    QCOW2 virtual machine image outputs
├── ova/      VMware OVA outputs
├── cloud/    Cloud provider images (AWS AMI, GCP image, Azure VHD)
└── bootc/    OCI bootable container images (for bootc-based deployments)
```

**Note:** Binary artifacts are gitignored. Only configuration files and README stubs live here in the repository.

---

## `repos/` — Package Repository and Channel Definitions

Defines the package channel structure, repo metadata configuration, and trusted public keys.

```
repos/
├── channels/     Channel configuration files (dev, beta, stable, lts)
├── manifests/    Repo manifest files describing package sets per channel
├── metadata/     Repo metadata templates and signing configuration
└── keys/         Public signing keys (GPG public keys, cosign public keys)
```

**Security rule:** Only **public** keys are committed here. Private keys never enter this directory or the repository.

---

## `sdk/` — Tools, Templates, and Schemas for Contributors

Resources for developers building on or contributing to PulsarOS.

```
sdk/
├── tools/       Helper tools: manifest linter, diff tool, channel query CLI
├── templates/   Starter templates for new manifests, roles, hardware overlays
└── schemas/
    ├── image-manifest.schema.json   JSON Schema for image manifests
    ├── role-manifest.schema.json    JSON Schema for role manifests
    └── profile.schema.json          JSON Schema for edition profile definitions
```

---

## `tests/` — Test Suites

Automated tests organized by test type. All tests must be runnable in CI without manual intervention.

```
tests/
├── smoke/        Quick sanity checks run on every build (< 5 min)
├── boot/         Boot tests: verify image boots to a working state (QEMU)
├── install/      Install tests: unattended install via preseed, verify result
├── update/       Update tests: apply an update, verify new version is running
├── rollback/     Rollback tests: trigger failure, verify automatic rollback
├── performance/  Baseline performance benchmarks (boot time, memory, disk)
└── security/     Security baseline checks (open ports, SBOM, signing verification)
```

**Convention:** Each test directory contains a `README.md` describing how to run tests locally.

---

## `labs/` — Experimental Work

Non-production experiments. Nothing here is part of the PulsarOS release pipeline.

```
labs/
├── lfs/     Linux From Scratch build experiments (learning only; see ADR-004)
├── yocto/   Yocto/OpenEmbedded build experiments for custom embedded targets
└── poc/     Proof-of-concept work: new features before ADR approval
```

**Rules:**
- Labs code is never imported into production directories without an ADR
- CI for labs is optional and runs in isolation
- Labs may break without blocking the main pipeline

---

## Ownership Summary

| Directory | Owner | Review Requirement |
|-----------|-------|--------------------|
| `docs/adr/` | Architecture | ADR process |
| `docs/security/` | Security | 2 security reviewers |
| `platform/` | Core platform | Full regression test |
| `profiles/` | Edition teams | Schema validation + tests |
| `hardware/` | Hardware enablement | Boot test on target |
| `packages/pulsar-*` | Package maintainers | Package test suite |
| `build/` | Release engineering | Pipeline test |
| `sdk/schemas/` | Architecture | ADR or schema review |
| `tests/` | QA | N/A (all welcome) |
| `labs/` | Anyone | No review required |

---

## Naming Conventions

| Entity | Convention | Example |
|--------|-----------|---------|
| Image manifest name | `{edition}-{variant}-{arch}` | `server-minimal-x86_64` |
| Role name | lowercase, hyphen-separated | `database`, `kiosk-lockdown` |
| Channel | lowercase | `stable`, `lts` |
| Version | `YY.MM` or `YY.MM-LTS` | `26.10`, `28.04-LTS` |
| Schema files | `{type}.schema.json` | `image-manifest.schema.json` |
| Build scripts | `{verb}-{noun}.sh` | `build-image.sh` |
| ADR IDs | `ADR-NNN` (zero-padded 3 digits) | `ADR-015` |

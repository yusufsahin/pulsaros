# PulsarOS — Architecture Decision Records (ADR Pack v2)

This document collects all accepted, proposed, and deprecated architecture decisions for PulsarOS. Each ADR is self-contained: context → decision → status → consequences.

ADR numbering is sequential. New ADRs must be appended here and assigned the next available number.

---

## ADR Status Legend

| Status | Meaning |
|--------|---------|
| `accepted` | Decision is in effect |
| `proposed` | Under discussion, not yet binding |
| `deprecated` | No longer applies; superseded or abandoned |
| `superseded` | Replaced by another ADR (referenced inline) |

---

## ADR-001 — Product Model: Single Family, Multiple Editions

**Status:** `accepted`
**Date:** 2026-04

### Context

Early planning explored building four independent Linux distributions — each with its own kernel tree, package pipeline, and release cadence. This would give maximum isolation per product but at very high cost: four separate CVE response pipelines, four installer codebases, four signing key hierarchies, and no shared ecosystem benefit.

### Decision

PulsarOS is a **single distribution family** with four **role-based editions**: Edge, Node, Server, Studio. All editions share a common Core layer. Differentiation lives in the Profile layer, not in separate codebases.

### Consequences

**Positive:**
- Single CVE/security response pipeline covers all editions
- Package signing, repo infrastructure, and release tooling are built once
- Users can migrate between editions without leaving the ecosystem
- Branding, versioning, and support contracts are unified

**Negative:**
- Core changes require regression testing across all four editions
- Profile isolation must be enforced by process and CI, not codebase separation

---

## ADR-002 — Edition Taxonomy

**Status:** `accepted`
**Date:** 2026-04

### Context

After choosing the single-family model, the specific editions must be named and scoped. The market splits cleanly into four deployment archetypes that share infrastructure but have distinct runtime characteristics.

### Decision

Four first-class editions:

| Edition | Primary Target |
|---------|---------------|
| **Edge** | IoT, gateway, kiosk, ARM |
| **Node** | Kubernetes node, container host |
| **Server** | Enterprise server, VM, bare metal |
| **Studio** | Developer workstation, desktop |

### Consequences

- Each edition gets a dedicated profile manifest under `profiles/<edition>/`
- Edition-specific tests live under `tests/` and reference their profile
- Future additions (e.g., a "Cloud" or "Embedded" edition) follow the same pattern

---

## ADR-003 — Mutable vs. Immutable Filesystem per Edition

**Status:** `accepted`
**Date:** 2026-04

### Context

Immutable (image-based) root filesystems dramatically reduce configuration drift, simplify rollback, and improve reproducibility. However, they require a more complex build and update stack and limit compatibility with traditional admin tooling.

### Decision

- **Edge → immutable** (A/B rootfs, overlay `/var` and `/etc`)
- **Node → immutable** (A/B rootfs, overlay `/var` and `/etc`)
- **Server → mutable** in Phase 1; atomic variant planned for Phase 2
- **Studio → mutable** in Phase 1; hybrid (Flatpak + immutable base) planned for Phase 2

The filesystem mode is encoded in the image manifest `filesystem.mode` field and enforced by the profile schema (`filesystem_mode_overrideable: false` for Edge and Node).

### Consequences

- Edge and Node build pipeline uses image-based composition tooling
- Server and Studio use traditional package install + chroot or live environment
- Phase 2 atomic variants for Server/Studio are tracked as future ADRs

---

## ADR-004 — LFS Role: Labs Only, Not Production Base

**Status:** `accepted`
**Date:** 2026-04

### Context

Linux From Scratch (LFS) was considered as a potential production base to achieve maximum control over the toolchain and package set. However, LFS offers no package manager, no automated CVE tracking, no upstream ABI guarantees, and extremely high ongoing maintenance cost for a production distro.

### Decision

LFS is **not** a production base for any PulsarOS edition. It lives exclusively in `labs/lfs/` as a learning and PoC environment. Production editions use an established upstream distribution as their base layer.

### Consequences

- `labs/lfs/` is clearly marked as non-production
- CI for `labs/` is optional and isolated from the main release pipeline
- Contributors interested in LFS experiments are welcome but their work cannot graduate to production without an ADR replacing this decision

---

## ADR-005 — Hybrid Technical Track: Image-Based vs. Curated Package

**Status:** `accepted`
**Date:** 2026-04

### Context

Forcing all four editions into a single technical delivery model creates tension: immutable image-based deployments are ideal for Edge and Node but inappropriate for Server and Studio users who expect live package management and familiar admin workflows.

### Decision

Two technical tracks coexist:

- **Track A — Curated Package:** Server, Studio. Traditional mutable package management with a `pulsar` CLI façade over the underlying package manager.
- **Track B — Image-Based Immutable:** Edge, Node. Atomic image updates with A/B rootfs, rollback, and OTA delivery.

### Consequences

- Build system must produce two distinct artifact types: package-installable ISOs/qcow2 (Track A) and raw/OCI images with A/B layout (Track B)
- Update agent has two code paths: `staged-ab` and `curated-package`
- Package manifests for Track A require full dependency resolution; Track B images are composed at build time

---

## ADR-006 — Package Manager Strategy: Façade over Upstream

**Status:** `accepted`
**Date:** 2026-04

### Context

Building a new low-level package manager from scratch (custom format, resolver, signing, delta, mirror protocol) is a multi-year engineering effort that would delay shipping usable editions. The risk of correctness errors in dependency resolution is high.

### Decision

PulsarOS Phase 1 does **not** introduce a new low-level package format. Instead:

1. An established upstream package system handles low-level dependency resolution, signing, and metadata
2. The `pulsar` CLI acts as a **façade**: it wraps and normalizes the upstream package manager's commands and adds Pulsar-specific behaviors (channel pinning, role activation, SBOM generation, rollback hooks)

### Consequences

- `packages/pulsar-cli/` implements the façade
- Upstream package manager is an implementation detail; the public API is always `pulsar <verb>`
- Switching the underlying package manager in a future phase does not change the user-facing CLI contract
- Phase 2 may introduce a Pulsar-native delta update format for Track B images

---

## ADR-007 — Release Channel Model

**Status:** `accepted`
**Date:** 2026-04

### Context

Users and operators have different risk tolerance for updates. Edge/Node devices in production cannot absorb the instability of dev builds; Studio developers benefit from faster access to new tooling.

### Decision

Four release channels, strictly ordered by stability:

```
dev → beta → stable → lts
```

Promotion between channels is gated by automated and manual quality checks (see Build Pipeline Spec). Packages and images are never promoted backward (no downgrade from stable to beta in a channel).

### Consequences

- Channel is a required field in all image manifests
- `pulsar channel switch` allows users to move forward in the channel ladder
- LTS channel has an extended support window and separate CVE SLA
- `dev` builds are internal-only and not published to public mirrors

---

## ADR-008 — Manifest-Based Image Definition

**Status:** `accepted`
**Date:** 2026-04

### Context

Ad-hoc build scripts that embed image composition logic directly (hardcoded package lists, inline service enable/disable, undocumented kernel flags) produce images that are hard to audit, reproduce, or diff between versions.

### Decision

Every PulsarOS image is defined by a **declarative YAML manifest** validated against the JSON Schema in `sdk/schemas/image-manifest.schema.json`. The build system reads the manifest and produces the image; no image-specific logic lives in build scripts.

### Consequences

- All image differences are visible in git diffs of manifest files
- The build system (`build/scripts/build-image.sh`) is manifest-agnostic
- Schema validation is a required CI gate: `build/scripts/validate-manifest.sh`
- Future image variants require only a new manifest file, not build script changes

---

## ADR-009 — Kernel Family Selection per Edition

**Status:** `accepted`
**Date:** 2026-04

### Context

Kernel version choice has significant implications for hardware support, security patch velocity, and ABI stability. Different editions have different optimal points on the LTS vs. mainline tradeoff.

### Decision

| Edition | Kernel Family | Rationale |
|---------|--------------|-----------|
| Edge | `lts` | Stability for long-running devices; security backports only |
| Node | `lts` | ABI stability required for container runtime compatibility |
| Server | `lts` | Enterprise certification and driver compatibility |
| Studio | `mainline` | Best hardware enablement for new GPUs, WiFi, and peripherals |

RT (`-rt`) patches are optional for Edge industrial use cases and are tracked as a future feature flag.

### Consequences

- Kernel config overlays live in `hardware/<platform>/kernel.config`
- Edition profiles enforce allowed kernel families via `kernel_families` in the profile schema
- Studio users on new hardware benefit from mainline features sooner

---

## ADR-010 — Init System: systemd for All Editions

**Status:** `accepted`
**Date:** 2026-04

### Context

Alternative init systems (OpenRC, s6, runit) were considered for Edge and Node to reduce footprint. However, the container and Kubernetes ecosystem has deep systemd dependencies (cgroup v2 management, journald, networkd, resolved), and abandoning systemd in Node edition would create significant compatibility gaps.

### Decision

All PulsarOS editions use **systemd** as the init system. For Edge, a minimal systemd configuration is applied (disabled unnecessary units, stripped debug tooling) rather than replacing systemd entirely.

### Consequences

- Unit management is consistent across all editions
- `pulsar role enable/disable` maps to `systemctl enable/disable`
- Edge footprint reduction is achieved through unit pruning and compile-time config, not init replacement
- Labs (`labs/lfs/`, `labs/yocto/`) may explore alternative init systems without affecting production

---

## ADR-011 — OTA Update Protocol for Immutable Editions (Edge / Node)

**Status:** `proposed`
**Date:** 2026-04

### Context

Edge and Node editions require a reliable over-the-air update mechanism that: delivers full image diffs or delta updates, verifies integrity before applying, supports staged rollout, and guarantees rollback if the new image fails its health check.

### Decision *(proposed)*

Use an A/B partition scheme where:

1. The inactive partition receives the new image
2. The bootloader is updated to boot the new partition on next restart
3. A post-boot health check (configurable timeout) runs
4. On success: the new partition is marked active permanently
5. On failure: bootloader reverts to the previous partition automatically

Delta updates (binary diff between image versions) are a Phase 2 optimization. Phase 1 delivers full image payloads.

### Consequences

- Disk layout for Edge and Node requires an A/B rootfs partition pair
- `pulsar-update-agent` implements the partition swap and health check logic
- `pulsar rollback` forces a manual revert to the previous partition
- Phase 2 delta protocol requires a content-addressable image store

---

## ADR-012 — Container Runtime for Node Edition

**Status:** `accepted`
**Date:** 2026-04

### Context

Node edition must be compatible with Kubernetes out of the box. The container runtime must implement the CRI (Container Runtime Interface) and be supported by current Kubernetes versions.

### Decision

`containerd` is the default container runtime for Node edition. It is CRI-native, actively maintained, and is the default in most managed Kubernetes distributions. Docker Engine is **not** installed by default (users may add it via a role if required for legacy workloads).

### Consequences

- `containerd` is in the `packages.include` list of the Node profile manifest
- `docker` is available as an optional role package, not a base package
- CRI socket path is `/run/containerd/containerd.sock`
- Image build must pull and configure the containerd CRI plugin

---

## ADR-013 — Artifact Signing Toolchain

**Status:** `accepted`
**Date:** 2026-04

### Context

Signed artifacts are a core design principle. The signing toolchain must cover: package files, repo metadata, image files, and release manifests.

### Decision

- **Package signing:** GPG/RPM sign or APT-style Release file signing (depends on upstream package system choice — to be resolved in ADR tracking the package system implementation)
- **Image signing:** `cosign` (Sigstore) for OCI images and image manifests
- **Release metadata signing:** `minisign` or `cosign` for release JSON and SBOM files
- **Key storage:** Signing private keys are **never** committed to the repository. They are managed in a hardware-backed key store (HSM or cloud KMS) in CI. Public keys are committed to `repos/keys/`.

### Consequences

- `build/scripts/sign-artifacts.sh` calls the appropriate signing tool per artifact type
- CI must be configured with access to the private key store
- Key rotation procedure is documented in `docs/security/security-baseline-spec.md`
- Consumers (end-users, mirrors) verify against public keys in `repos/keys/`

---

## ADR-014 — CI Platform

**Status:** `proposed`
**Date:** 2026-04

### Context

The build, test, and release pipeline must be automated and reproducible. The CI platform must support: cross-architecture builds (x86_64 and arm64), container and VM-based test environments, artifact signing, and mirror publishing.

### Decision *(proposed)*

Use a **self-hosted CI runner** (GitHub Actions self-hosted or GitLab CI) with the following capabilities:

- `x86_64` native runners
- `arm64` native runners (or QEMU emulation for arm64 builds)
- Privileged runners for VM/QEMU-based boot tests
- Isolated runners for signing steps (access to HSM/KMS)

Platform selection (GitHub Actions vs. GitLab CI) is deferred to project infrastructure provisioning. The pipeline definition files in `build/pipelines/` must be portable between the two.

### Consequences

- `build/pipelines/` contains CI pipeline definitions
- Pipeline steps reference `build/scripts/` entry points (not inline shell)
- Boot tests require privileged runners capable of running QEMU VMs
- Signing runners are network-isolated except for KMS access

---

## ADR-015 — SBOM Generation

**Status:** `accepted`
**Date:** 2026-04

### Context

Software Bill of Materials (SBOM) generation is required for compliance, supply chain security, and vulnerability management. Operators deploying PulsarOS in regulated environments need to audit exactly what software versions are present.

### Decision

Every released image includes a signed SBOM in **SPDX** format. SBOM generation is a mandatory stage in the build pipeline (between image compose and artifact signing). SBOMs are published alongside image artifacts.

Tools: `syft` (Anchore) for SBOM generation, `cosign` for SBOM signing.

### Consequences

- Build pipeline stage 8 (SBOM generation) calls `syft` on the composed image
- SBOM is attached to the image signing envelope via `cosign attest`
- `security.sbom: true` in the image manifest is required for release channel images
- `dev` channel images may omit SBOM (for build speed) but `beta`, `stable`, and `lts` must always include it

---

*End of ADR Pack v2. New ADRs start at ADR-016.*

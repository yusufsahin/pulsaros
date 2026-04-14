# PulsarOS — Build Pipeline Specification

This document defines the build, test, signing, and publishing pipeline for all PulsarOS editions. Every stage is described: inputs, tooling, outputs, and promotion gates.

---

## Pipeline Entry Points

All pipeline executions start from one of these triggers:

| Trigger | Purpose | Target Channel |
|---------|---------|---------------|
| Push to `dev` branch | Integration build | `dev` |
| PR merge to `dev` | Full smoke + boot test | `dev` |
| Manual promotion | Quality gate approval | `beta` |
| Manual promotion | QA sign-off | `stable` |
| Formal LTS release | LTS team approval | `lts` |
| Nightly scheduled | Full regression suite | `dev` / `beta` |

---

## Artifact Matrix

The pipeline produces the following artifact combinations per release:

| Edition | x86_64 | arm64 | Formats |
|---------|--------|-------|---------|
| Edge | ✓ | ✓ | `raw`, `recovery-image` |
| Node | ✓ | ✓ | `qcow2`, `raw`, `bootc` |
| Server | ✓ | – | `iso`, `qcow2`, `ova` |
| Studio | ✓ | – | `iso`, `qcow2` |

> arm64 for Server and Studio is planned for Phase 2.

---

## Pipeline Stages

### Stage 1 — Manifest Validation

**Tool:** `build/scripts/validate-manifest.sh`
**Input:** All YAML manifests in `profiles/`
**Output:** Pass/fail per manifest

Validates:
- YAML syntax
- JSON Schema compliance (`sdk/schemas/image-manifest.schema.json`)
- Profile constraint checks (see Schema Spec)
- Role manifest validation (for any roles referenced)

**Gate:** All manifests must pass. Pipeline aborts on any failure.

---

### Stage 2 — Dependency Resolution

**Tool:** Upstream package manager (wrapped by build system)
**Input:** `packages.include` and `packages.exclude` from validated manifest + profile `base_packages`
**Output:** Resolved package list with pinned versions, dependency graph

Operations:
- Resolve full transitive dependency tree
- Pin all package versions to the channel's snapshot
- Detect and fail on unresolvable conflicts
- Output: `build/images/{name}/package-list.lock`

**Gate:** Zero unresolvable conflicts.

---

### Stage 3 — Package Selection and Download

**Tool:** Build system package fetch
**Input:** `package-list.lock`
**Output:** Local package cache

Operations:
- Download all packages from the channel repo
- Verify package signatures against `repos/keys/`
- Fail on any unsigned or invalid signature

**Gate:** All packages verified.

---

### Stage 4 — Image Composition

**Tool:** Edition-specific composition tool (chroot + debootstrap / dnf buildroot / mkosi / custom)
**Input:** Package cache, manifest, profile overlay, hardware overlay
**Output:** Intermediate root filesystem directory

Operations:
- Set up clean root filesystem
- Install packages in dependency order
- Apply profile service enable/disable
- Apply kernel config overlay and build/install kernel
- Apply hardware overlay (dtb, firmware, boot loader config)
- Apply sysctl overlay
- Apply hardening profile
- Write image metadata file

Track A (Server, Studio): chroot-based package install
Track B (Edge, Node): image compose with A/B partition layout

**Gate:** Composition exits 0, root filesystem sanity check passes.

---

### Stage 5 — Image Packaging

**Tool:** `build/scripts/build-image.sh` output stage
**Input:** Root filesystem directory, output format list from manifest
**Output:** Raw artifact files (`.iso`, `.raw`, `.qcow2`, `.ova`, `.tar.zst` for bootc)

Format-specific operations:

| Format | Tooling |
|--------|---------|
| `iso` | `xorriso` (hybrid BIOS/UEFI) |
| `raw` | `truncate` + `mkfs` + `rsync` + loop device |
| `qcow2` | `qemu-img convert` from raw |
| `ova` | `ovftool` or manual OVF packaging |
| `bootc` | `buildah` or `podman build` |
| `recovery-image` | Minimal raw + firstboot seed template |

**Gate:** Output file size within expected range. File checksum recorded.

---

### Stage 6 — Smoke Boot Test

**Tool:** QEMU (x86_64 and arm64 via QEMU user-mode or KVM)
**Input:** Produced image artifacts
**Output:** Boot test report

Tests:
- Image boots to a systemd target
- Core services are active (`sshd`, `NetworkManager` or `systemd-networkd`, `pulsar-update-agent`)
- No critical systemd units failed
- SSH login possible (injected test key)

Test scripts: `tests/boot/`
Timeout: 3 minutes per image

**Gate:** 100% of required services active. No failed critical units.

---

### Stage 7 — Install / Update Test

**Tool:** QEMU + automated preseed
**Input:** ISO or qcow2 artifact
**Output:** Install test report

Tests (per applicable format):
- Unattended install completes without errors
- First-boot tasks complete
- System boots to correct target post-install
- `pulsar system info` returns correct edition, version, and channel

Test scripts: `tests/install/`, `tests/update/`

**Gate:** All critical test cases pass.

---

### Stage 8 — SBOM Generation

**Tool:** `syft` (Anchore)
**Input:** Root filesystem from Stage 4, final image artifact from Stage 5
**Output:** SPDX JSON SBOM file per artifact

Operations:
- Run `syft` on root filesystem
- Output SBOM as `{image-name}-{version}-{arch}.sbom.spdx.json`
- Record SBOM checksum

**Gate:** SBOM file generated and non-empty. Required for `beta`, `stable`, `lts` channels.

---

### Stage 9 — Security Scan

**Tool:** `grype` (Anchore) or equivalent CVE scanner
**Input:** SBOM from Stage 8
**Output:** Vulnerability report

Operations:
- Scan SBOM for known CVEs
- Classify findings by severity (Critical, High, Medium, Low)
- Block release on any Critical severity CVE without a documented exception

**Gate:**
- `dev` channel: report only (no block)
- `beta`, `stable`, `lts`: no Critical CVEs without approved exception

---

### Stage 10 — Artifact Signing

**Tool:** `build/scripts/sign-artifacts.sh`
**Input:** Image artifacts, SBOM files, release metadata
**Output:** Signed artifacts + `.sig` / `.cosign` attestation files

Operations:
- Sign image artifacts with `cosign sign-blob`
- Attach SBOM via `cosign attest`
- Sign release metadata JSON with `minisign`
- Verify all signatures immediately after creation

Key management: Private keys are in CI secrets or HSM. Public keys are in `repos/keys/`.

**Gate:** All signatures verify successfully.

---

### Stage 11 — Artifact Publishing

**Tool:** Mirror publish scripts
**Input:** Signed artifacts, signatures, SBOM, release metadata
**Output:** Artifacts available on channel CDN/mirror

Operations:
- Upload to channel-specific storage bucket or mirror
- Update channel metadata index
- Trigger CDN invalidation

**Gate:** Artifacts accessible from at least one mirror. Checksums verified.

---

## Promotion Gates

Promotion between channels requires passing all stages **and** these additional gates:

### `dev` → `beta`

- Manual approval by Release Engineering
- All boot tests green on latest build
- No open Critical CVEs

### `beta` → `stable`

- Manual approval by Release Engineering + Product
- Full regression test suite green (`tests/smoke/`, `tests/boot/`, `tests/install/`, `tests/update/`, `tests/rollback/`)
- Security scan clean (no Critical, no High without exception)
- SBOM published
- Release notes written

### `stable` → `lts`

- Manual approval by LTS release committee
- All `stable` gates passed
- Extended regression run (including `tests/performance/`, `tests/security/`)
- LTS branch created
- Support lifecycle document updated

---

## Rollback Tests

Rollback tests (`tests/rollback/`) are run as part of the regression suite for `beta` and above:

1. Boot image version N
2. Apply update to version N+1
3. Force health check failure (simulated)
4. Verify automatic rollback to version N
5. Verify `pulsar system info` reports version N
6. Verify `pulsar rollback` works from manual trigger

---

## Build Environment Requirements

| Requirement | Spec |
|------------|------|
| x86_64 runner | 8+ cores, 16GB RAM, 100GB disk |
| arm64 runner | 4+ cores, 8GB RAM, 50GB disk (or QEMU arm64) |
| Privileged runner | Required for QEMU boot tests and loop devices |
| Signing runner | Isolated from public network; KMS/HSM access only |
| OS | Ubuntu 24.04 LTS (build host) |

---

## Pipeline Definition Files

Pipeline definitions are in `build/pipelines/`. They call scripts from `build/scripts/`; they contain no inline shell logic.

| File | Purpose |
|------|---------|
| `build/pipelines/ci.yaml` | Per-commit build + smoke test |
| `build/pipelines/nightly.yaml` | Full regression suite |
| `build/pipelines/release.yaml` | Promotion + signing + publish |

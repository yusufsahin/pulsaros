# PulsarOS — Release Engineering Specification

This document defines version format, channel model, release cadence, artifact lifecycle, mirror strategy, hotfix process, and end-of-life policy for PulsarOS.

---

## Version Format

```
YY.MM           Standard release     e.g. 26.10
YY.MM-LTS       Long-term support    e.g. 28.04-LTS
YY.MM.P         Patch release        e.g. 26.10.1
YY.MM-LTS.P     LTS patch release    e.g. 28.04-LTS.1
```

- `YY` = two-digit year (26 = 2026)
- `MM` = two-digit month of planned release
- `P` = incremental patch number (starts at 1 for first patch, omitted in base release)

**Convention:** Versions target a planned release month. If a release slips, the version number is not changed — it still reflects the target month, not the actual release month.

---

## Release Cadence

| Release Type | Frequency | Support Window |
|-------------|-----------|----------------|
| Standard | Every 6 months (April, October) | 12 months from release |
| LTS | Every 2 years (April, even years) | 5 years from release |
| Patch | As needed (CVE, critical bugs) | Same as parent release |

**Planned release schedule:**

| Version | Type | Target Date |
|---------|------|-------------|
| 26.04 | Standard | April 2026 |
| 26.10 | Standard | October 2026 |
| 27.04 | Standard | April 2027 |
| 27.10 | Standard | October 2027 |
| 28.04-LTS | LTS | April 2028 |

---

## Channel Model

```
dev  →  beta  →  stable  →  lts
```

| Channel | Audience | Stability | Update Frequency |
|---------|----------|-----------|-----------------|
| `dev` | Developers, CI | Unstable | Every commit / nightly |
| `beta` | Testers, early adopters | Semi-stable | Weekly |
| `stable` | Production users | Stable | Monthly patch, 6-month minor |
| `lts` | Enterprise, long-lived systems | Highest | Security patches only (monthly) |

### Channel Pinning

Users and image manifests pin to a channel. The update agent delivers updates within the pinned channel.

```bash
pulsar channel current          # show current channel
pulsar channel switch stable     # switch to stable channel
```

Switching to a lower-stability channel (e.g., `stable` → `beta`) is blocked by default and requires `--force`.

### Channel Promotion Process

Artifacts are promoted between channels through the build pipeline promotion gates (see Build Pipeline Spec). Once promoted, an artifact version is never reverted to a lower channel.

---

## Artifact Lifecycle

```
Build (dev)  →  Promote to beta  →  Promote to stable  →  Promote to lts
     │                │                     │                    │
  7 days           30 days              12 months            5 years
  retention        retention            support              support
```

### Artifact Retention Policy

| Channel | Retention | Archive |
|---------|-----------|---------|
| `dev` | Last 50 builds or 7 days | No permanent archive |
| `beta` | Last 10 releases or 30 days | No permanent archive |
| `stable` | All releases for support window | Permanent archive |
| `lts` | All releases for support window | Permanent archive |

---

## Artifact Types and Storage

Each release publishes the following per edition × arch combination:

```
{name}-{version}-{arch}.iso           Bootable installer ISO
{name}-{version}-{arch}.iso.sha256    SHA-256 checksum
{name}-{version}-{arch}.iso.sig       cosign signature
{name}-{version}-{arch}.qcow2        QCOW2 virtual machine image
{name}-{version}-{arch}.qcow2.sha256
{name}-{version}-{arch}.qcow2.sig
{name}-{version}-{arch}.raw           Raw disk image
{name}-{version}-{arch}.raw.sha256
{name}-{version}-{arch}.raw.sig
{name}-{version}-{arch}.sbom.spdx.json  SBOM (beta, stable, lts only)
release.json                              Release metadata
release.json.minisig                      Signed release metadata
```

---

## Mirror and CDN Strategy

### Tier 1 — Official Origin

Hosted on object storage (e.g., S3-compatible). Receives all artifacts directly from the build pipeline. Not intended for direct end-user downloads.

### Tier 2 — CDN

CDN fronts the Tier 1 origin for all end-user downloads. Provides:
- Geographic distribution
- DDoS mitigation
- Cache for popular artifacts

### Tier 3 — Community Mirrors

Third-party mirrors sync from Tier 2 via rsync. Mirror list is published at `repos/channels/mirror-list.txt`. Requirements for mirror registration:
- Minimum 500GB storage
- rsync access to CDN sync endpoint
- Agree to mirror terms of use

### Air-Gapped / Offline Mirror

For air-gapped deployments, the `pulsar` CLI supports configuring a local mirror:

```bash
pulsar channel set-mirror http://internal-mirror.corp.example/pulsaros/
```

The local mirror must host the same directory structure as the official mirror. Setup guide: `docs/operations/offline-mirror-setup.md` (to be written).

---

## Release Metadata Format

Each release ships a `release.json` that is machine-readable and signed:

```json
{
  "name": "server-minimal-x86_64",
  "version": "26.10",
  "channel": "stable",
  "edition": "server",
  "arch": "x86_64",
  "release_date": "2026-10-15T00:00:00Z",
  "eol_date": "2027-10-15T00:00:00Z",
  "artifacts": [
    {
      "format": "iso",
      "filename": "server-minimal-x86_64-26.10.iso",
      "size_bytes": 1073741824,
      "sha256": "abc123...",
      "sig_url": "https://dl.pulsaros.dev/stable/server-minimal-x86_64-26.10.iso.sig"
    }
  ],
  "sbom_url": "https://dl.pulsaros.dev/stable/server-minimal-x86_64-26.10.sbom.spdx.json",
  "changelog_url": "https://docs.pulsaros.dev/releases/26.10",
  "signing_key_fingerprint": "ABCD1234..."
}
```

---

## Hotfix Process

A hotfix is a patch release that addresses a Critical CVE or severe regression outside the normal release cadence.

### Hotfix Criteria

| Severity | Timeline |
|----------|---------|
| Critical CVE (CVSS 9.0+) | Patch within 72 hours of confirmed fix availability |
| High CVE (CVSS 7.0–8.9) | Patch within 14 days |
| Critical regression (data loss, boot failure) | Patch within 7 days |
| High regression | Patch within 30 days |

### Hotfix Workflow

```
1. Security team identifies issue and assigns severity
2. Create hotfix branch from stable (or lts) tag
3. Apply minimal fix — no unrelated changes
4. Run full regression suite (accelerated: boot + install + security tests)
5. Generate patch release version (e.g., 26.10.1)
6. Sign and publish to affected channels
7. Notify subscribers via security advisory
8. Post advisory to docs.pulsaros.dev/security/advisories/
```

---

## End-of-Life Policy

When a release reaches end-of-life:

1. Release is moved to archive storage (no longer on primary CDN)
2. `release.json` `eol_date` field is set (it was already set at release time)
3. `pulsar update` on EOL systems shows a deprecation warning
4. Security patches stop
5. Community mirrors are asked (not required) to remove the release

### EOL Timeline

| Release | EOL Date |
|---------|---------|
| 26.04 | April 2027 |
| 26.10 | October 2027 |
| 27.04 | April 2028 |
| 27.10 | October 2028 |
| 28.04-LTS | April 2033 |

---

## LTS Release Process

LTS releases require additional steps beyond standard releases:

1. LTS candidate is cut from `stable` at feature freeze
2. LTS-specific regression suite runs (extended duration, more hardware combinations)
3. LTS release committee sign-off (Engineering + Product + Security leads)
4. LTS branch created: `lts/28.04`
5. LTS branch receives security patches only; no new features
6. LTS kernel is pinned to a stable LTS kernel branch
7. LTS package set is frozen; only security and critical bug updates

---

## Upgrade Paths

Supported upgrade paths:

| From | To | Method |
|------|----|--------|
| N (standard) | N+1 (standard) | `pulsar update` |
| N (standard) | N.M-LTS (LTS) | `pulsar channel switch lts && pulsar update` |
| N-LTS | N+1-LTS | `pulsar update` (within LTS track) |
| N-LTS | N+2-LTS | Supported; skip-version upgrade |

Downgrade (e.g., from 26.10 to 26.04) is not supported via `pulsar update`. Use a fresh install or rollback to a snapshot.

---

## Package Channel Management

Package repositories are organized by channel:

```
repos/channels/
├── dev.yaml        Dev channel repo configuration
├── beta.yaml       Beta channel repo configuration
├── stable.yaml     Stable channel repo configuration
└── lts.yaml        LTS channel repo configuration
```

Each file defines:
- Primary repo URL
- Mirror fallback list
- Signing key fingerprint
- Package set filter (which `pulsar-*` packages are included)
- Allowed package versions (pinned snapshot for `stable` and `lts`)

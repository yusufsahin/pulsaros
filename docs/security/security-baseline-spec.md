# PulsarOS — Security Baseline Specification

This document defines the security model for PulsarOS: signing infrastructure, key hierarchy, trusted boot chain, per-edition hardening checklists, SBOM requirements, CVE response process, and audit logging baseline.

---

## Design Principles

1. **Sign everything** — packages, repos, images, release metadata, SBOMs
2. **Defense in depth** — multiple independent controls, not a single gate
3. **Minimal attack surface** — each edition includes only what it needs
4. **Fail secure** — if verification fails, the system refuses to proceed
5. **Auditable** — every security-relevant event is logged and retained
6. **Reproducible** — same inputs → same signed outputs (builds are deterministic)

---

## Signing Infrastructure

### Artifact Types and Signing Methods

| Artifact | Signing Tool | Key Type | Verification |
|----------|-------------|----------|-------------|
| Individual packages | GPG (detached .sig) | RSA-4096 or Ed25519 | Package manager signature check |
| Repo metadata | GPG (InRelease / repomd.xml.asc) | RSA-4096 or Ed25519 | Package manager repo verification |
| Image files (.iso, .raw, .qcow2) | `cosign sign-blob` | ECDSA P-256 (Sigstore) | `cosign verify-blob` |
| OCI / bootc images | `cosign sign` | ECDSA P-256 (Sigstore) | `cosign verify` |
| SBOM files | `cosign attest` | ECDSA P-256 (Sigstore) | `cosign verify-attestation` |
| Release metadata (release.json) | `minisign` | Ed25519 | `minisign -V` |

### Public Key Publication

All public keys are committed to `repos/keys/`:

```
repos/keys/
├── package-signing.pub         GPG public key for package signing
├── repo-signing.pub            GPG public key for repo metadata signing
├── image-signing.pub           cosign public key for image/SBOM signing
└── release-metadata.pub        minisign public key for release.json signing
```

### Private Key Management

Private signing keys are **never** committed to the repository. Key storage policy:

| Environment | Key Storage |
|-------------|------------|
| Production (release) | HSM (Hardware Security Module) or cloud KMS |
| CI/CD pipeline | CI secrets manager (encrypted at rest, ephemeral access) |
| Developer (dev channel only) | Local GPG keyring (for dev builds only, not production) |

### Key Rotation

Key rotation procedure (yearly or on compromise):

1. Generate new key pair in HSM/KMS
2. Create a transition period (old and new keys both trusted for 30 days)
3. Publish new public key to `repos/keys/` via a signed commit on the `lts` or `stable` branch
4. Update all channel configuration files with new key fingerprint
5. Re-sign any artifacts that will still be served (LTS artifacts)
6. After transition period: revoke old key, remove from `repos/keys/`
7. Publish key rotation advisory

---

## Trusted Boot Chain

### UEFI Secure Boot

PulsarOS supports Secure Boot on all editions where the platform allows it:

```
UEFI Firmware
  └── Secure Boot key database (PK, KEK, DB)
        └── Signed shim (Microsoft-signed for broad hardware compatibility)
              └── Signed GRUB2 / systemd-boot
                    └── Signed kernel (bzImage)
                          └── Signed initramfs (optional, via kernel lockdown)
                                └── Trusted root filesystem (dm-verity for immutable editions)
```

**Secure Boot enforcement per edition:**

| Edition | Default | Override |
|---------|---------|---------|
| Edge | `optional` | Can be set to `required` |
| Node | `optional` | Can be set to `required` |
| Server | `optional` | Can be set to `required` |
| Studio | `optional` | User can disable for custom kernels |

### dm-verity (Immutable Editions)

Edge and Node use `dm-verity` to protect the root filesystem from tampering:

1. Root filesystem is built as a read-only block device
2. A verity hash tree is generated at build time
3. The root hash is embedded in the kernel cmdline (signed by Secure Boot chain)
4. At boot, dm-verity verifies every read block against the hash tree
5. Any tampering causes the read to fail immediately

This means the root filesystem cannot be modified at runtime — all persistent state is on overlay volumes (`/var`, `/etc`).

---

## Per-Edition Hardening Checklist

### Common Baseline (All Editions)

- [ ] Default firewall policy: `ACCEPT` established, `DROP` new incoming (except allowed services)
- [ ] SSH: `PasswordAuthentication no`, `PermitRootLogin no`, `MaxAuthTries 3`
- [ ] SSH: `AllowTcpForwarding no` (unless explicitly required by profile/role)
- [ ] `sshd` listens on non-default port: optional (documented, not enforced by default)
- [ ] All packages signed; unsigned package install blocked
- [ ] All repo metadata signed; unsigned repo blocked
- [ ] Kernel: `kernel.dmesg_restrict=1`, `kernel.kptr_restrict=2`
- [ ] Kernel: `net.ipv4.conf.all.accept_redirects=0`, `net.ipv4.conf.all.send_redirects=0`
- [ ] Kernel: `fs.suid_dumpable=0`
- [ ] No world-writable files outside `/tmp` and `/var/tmp`
- [ ] `/tmp` mounted with `noexec,nosuid`
- [ ] Audit logging enabled (`auditd`)
- [ ] Core dumps disabled or redirected to `/var/crash` only
- [ ] Time synchronization enabled (`chronyd` or `systemd-timesyncd`)
- [ ] Login banners configured (`/etc/issue`, `/etc/issue.net`)
- [ ] Idle session timeout: 15 minutes (SSH), 10 minutes (TTY)

### Edge Additional Hardening

- [ ] dm-verity on root filesystem
- [ ] A/B partition rollback enabled
- [ ] Hardware watchdog active
- [ ] Kiosk mode: if enabled — single-app shell, VT switching disabled, USB storage disabled
- [ ] Device identity cert provisioned at firstboot
- [ ] Network interface whitelist (only expected interfaces active)
- [ ] SSH access: key-only, limited to management VLAN if possible
- [ ] Bluetooth: disabled by default unless required

### Node Additional Hardening

- [ ] dm-verity on root filesystem
- [ ] Container runtime seccomp profiles enforced
- [ ] No privileged containers by default (policy enforced by `pulsar-policy-agent`)
- [ ] Kubernetes API server access via TLS only
- [ ] Host network namespace not shared with workload containers (policy)
- [ ] `AppArmor` profiles for containerd and kubelet
- [ ] Node filesystem minimization: no package manager, no compiler, no `curl`/`wget` in path
- [ ] Kubelet: `anonymous-auth=false`, `authorization-mode=Webhook`

### Server Additional Hardening

- [ ] `AppArmor` or `SELinux` enforcing for all long-running services
- [ ] Enterprise auth integration (SSSD, PAM) tested and hardened
- [ ] Storage volumes encrypted at rest (LUKS) where `disk_encryption: required`
- [ ] Sudo configured with `requiretty`, per-command allowlisting for service accounts
- [ ] NTP authentication if internal NTP server is available
- [ ] Remote syslog to SIEM if enterprise_auth_config present
- [ ] Package manager: only allow packages from signed, curated repos
- [ ] Role-specific hardening applied when role is activated (e.g., PostgreSQL pg_hba.conf)

### Studio Additional Hardening

- [ ] Flatpak sandbox enforced for all Flatpak apps
- [ ] `AppArmor` profiles for browsers and email clients
- [ ] Screen lock after 5 minutes of inactivity
- [ ] Full disk encryption (LUKS) offered during install; default `supported` → suggest to user
- [ ] Developer mode: logged and opt-in; does not disable security controls globally
- [ ] Enterprise auth: SSSD for AD login if configured
- [ ] USB storage: allowed by default; can be disabled via policy for corporate deployments

---

## SBOM Requirements

### When SBOMs Are Generated

| Channel | SBOM Required |
|---------|--------------|
| `dev` | Optional (generated but not gated) |
| `beta` | Required |
| `stable` | Required |
| `lts` | Required |

### SBOM Format

All SBOMs are in **SPDX 2.3** JSON format. Each SBOM includes:

- Document creation info (tool version, timestamp)
- Package inventory: name, version, PURL, license, source URL
- File inventory: checksums for key files
- Relationship graph: DESCRIBES, DEPENDS_ON

### SBOM Signing

SBOMs are attached to image signatures via `cosign attest`:

```bash
cosign attest --predicate sbom.spdx.json --type spdxjson image:tag
```

Consumers verify with:

```bash
cosign verify-attestation --type spdxjson image:tag
```

### SBOM Retention

SBOMs are retained for the same lifetime as the image artifact they describe (see Release Engineering Spec for retention policy). LTS SBOMs are retained for the full 5-year support window.

---

## CVE Response Process

### Severity Classification

PulsarOS uses CVSS 3.1 base scores:

| Score | Severity | Response SLA |
|-------|----------|-------------|
| 9.0 – 10.0 | Critical | 72 hours (patch availability) |
| 7.0 – 8.9 | High | 14 days |
| 4.0 – 6.9 | Medium | 90 days (or next scheduled release) |
| 0.1 – 3.9 | Low | Next scheduled release |

### CVE Workflow

```
1. CVE disclosed (NVD, distro mailing lists, security researcher)
2. Security team triages: affected packages, affected editions, CVSS score
3. If Critical or High: create private security issue, assign engineer
4. Engineer develops fix on private branch
5. Patch tested against affected edition(s)
6. Hotfix release created (see Release Engineering Spec)
7. Publish security advisory at docs.pulsaros.dev/security/advisories/
8. Notify LTS subscribers via email
9. CVE entry updated with PulsarOS advisory URL
```

### SBOM-Driven CVE Detection

`grype` or equivalent CVE scanner runs against every SBOM in the pipeline. Findings are posted to the security tracking system automatically. Security team reviews Critical/High findings before `beta` promotion.

---

## Audit Logging Baseline

### What Is Logged

All editions with `audit_logging: enabled` (Server default, Edge/Node optional) capture:

| Event Category | Examples |
|---------------|---------|
| Authentication | SSH login success/fail, `sudo` invocations, PAM events |
| Privilege escalation | `sudo`, `su`, `pkexec` use |
| File access | Reads/writes to `/etc/passwd`, `/etc/shadow`, `/etc/sudoers` |
| Process execution | Any execution as root |
| Network events | New listening sockets, outbound connections (rate-limited) |
| Package management | Package install/remove/upgrade |
| Kernel events | Module load, seccomp violations, AppArmor denials |
| Pulsar CLI | All `pulsar` commands with user identity and timestamp |

### Log Format

Audit logs are written by `auditd` to `/var/log/audit/audit.log`. Structured output (JSON) is available via `audit2json` or `ausearch --format text`.

### Log Retention

| Channel | Local Retention | Remote SIEM |
|---------|----------------|------------|
| `stable`, `lts` | 90 days minimum | Recommended |
| `dev`, `beta` | 30 days | Optional |
| Edge (field device) | 30 days + ring buffer | Optional (bandwidth constrained) |

### Log Integrity

For `lts` and enterprise Server deployments, audit logs should be forwarded to a remote syslog/SIEM in real time to prevent tampering by a compromised local account. `rsyslog` with TLS-encrypted forwarding is pre-configured in the Server edition.

---

## Supply Chain Security

### Build Reproducibility

PulsarOS builds are deterministic: given the same manifest, package snapshot, and signing key, the build produces byte-for-byte identical output. This allows third parties to independently verify the build.

Reproducibility is verified in the nightly pipeline by building the same manifest twice and comparing checksums.

### Dependency Provenance

All packages included in a PulsarOS image must:
1. Come from a signed, trusted package repository
2. Have a verifiable upstream source URL recorded in the SBOM
3. Not include packages with `Provides:` that shadow system packages without explicit allowlisting

### Build Environment Isolation

Build containers are:
- Run from a pinned, signed base image
- Network-isolated during the composition stage (to prevent exfiltration of build secrets)
- Ephemeral: destroyed after the build completes

---

## Security Contact

Security issues should be reported privately before public disclosure. Contact details and PGP key for encrypted reports: `docs/security/SECURITY.md` (to be created).

Responsible disclosure window: 90 days from first private report to public disclosure, extendable by mutual agreement.

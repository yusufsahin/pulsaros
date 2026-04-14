# PulsarOS — Schema Specification

This document is the field-by-field reference for all PulsarOS manifest schemas. The authoritative machine-readable schemas live in `sdk/schemas/`. This document adds context, constraints, and examples that are not expressible in JSON Schema alone.

---

## Schema Files

| Schema | File | Used by |
|--------|------|---------|
| Image Manifest | `sdk/schemas/image-manifest.schema.json` | Build system, CI validation |
| Role Manifest | `sdk/schemas/role-manifest.schema.json` | `pulsar role enable`, build system |
| Edition Profile | `sdk/schemas/profile.schema.json` | Profile resolver, build system |

---

## Schema Versions

All schemas use JSON Schema draft 2020-12. The `$id` field encodes the schema version:

```
https://pulsaros.dev/schemas/{type}/v{N}
```

Breaking changes increment the version. Additive changes (new optional fields) do not require a version bump but must be backwards-compatible.

---

## Image Manifest Schema

### Required Fields

| Field | Type | Description |
|-------|------|-------------|
| `name` | string | Unique image identifier. Pattern: `[a-z][a-z0-9-]+`. Convention: `{edition}-{variant}-{arch}`. |
| `version` | string | PulsarOS version. Pattern: `YY.MM` or `YY.MM-LTS`. Example: `26.10`. |
| `base` | string (enum) | Always `core`. Reserved for future base variants. |
| `profile` | string (enum) | Edition: `edge`, `node`, `server`, `studio`. |
| `arch` | string (enum) | CPU architecture: `x86_64`, `arm64`, `rpi`. |
| `channel` | string (enum) | Release channel: `dev`, `beta`, `stable`, `lts`. |
| `filesystem` | object | Filesystem mode and layout. See below. |
| `outputs` | array | Required output formats. Min 1 item. |

### `filesystem` Object

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `mode` | enum | yes | `mutable` or `immutable`. Enforced by profile schema. |
| `layout` | enum | no | `ab-rootfs` (immutable), `single-root` (default), `custom`. |
| `overlay.writable` | string[] | no | Paths writable via overlay on immutable images. Typical: `/var`, `/etc`, `/home`. |
| `partitions` | object | no | Size hints for mutable images. Values are strings like `"20G"` or `"auto"`. |

**Constraint:** If `mode: immutable`, `layout` should be `ab-rootfs`. If `mode: mutable`, `overlay` must not be set.

### `packages` Object

| Field | Type | Description |
|-------|------|-------------|
| `include` | string[] | Packages added to the image. These are resolved on top of the profile's `base_packages.required`. |
| `exclude` | string[] | Packages removed. Cannot exclude items in the profile's `base_packages.required`. |

**Constraint:** The build system resolves the final package set as: `profile.base_packages.required` ∪ `manifest.packages.include` − `manifest.packages.exclude` − `profile.base_packages.forbidden`.

### `services` Object

| Field | Type | Description |
|-------|------|-------------|
| `enable` | string[] | Systemd units to `systemctl enable` in the image. |
| `disable` | string[] | Systemd units to `systemctl disable`. Cannot conflict with `profile.base_services.always_enabled`. |
| `enable_conditional` | string[] | Units enabled only if their package is present (no error if absent). |

### `kernel` Object

| Field | Type | Description |
|-------|------|-------------|
| `family` | enum | `lts`, `mainline`, `rt`, `custom`. Must be in `profile.kernel_families`. |
| `config_overlay` | string | Repo-relative path to a kernel config overlay file. |
| `modules` | string[] | Module names included in the initramfs. |
| `cmdline_extra` | string | Appended to the base kernel command line. |
| `sysctl_overlay` | object | Key/value pairs written to `/etc/sysctl.d/99-pulsar.conf`. |

### `features` Array

Named feature flags that activate specific build-time or runtime behaviors. Allowed values are defined in the profile's `features_available` list.

| Feature | Behavior |
|---------|---------|
| `rollback` | Enables A/B partition setup and rollback tooling |
| `watchdog` | Integrates hardware watchdog daemon |
| `ota-ready` | Configures update agent for staged OTA delivery |
| `health-check` | Runs post-update health check before committing new image |
| `kiosk-shell-optional` | Adds kiosk shell package (not enabled by default) |
| `node-reprovision` | Adds tooling for clean node wipe and re-join |
| `declarative-bootstrap` | Enables ignition/cloud-init compatible firstboot |
| `zero-downtime-drain` | Pre-update `kubectl drain`, post-update `kubectl uncordon` |
| `long-term-support` | Marks image for LTS release track |
| `storage-role-ready` | Installs storage role prerequisites at build time |
| `database-role-ready` | Installs database role prerequisites at build time |
| `desktop-installer` | Includes graphical installer package |
| `developer-mode` | Enables privileged developer mode flags |
| `app-sandboxing` | Enables Flatpak + AppArmor integration |

### `outputs` Array

At least one output format is required.

| Value | Format |
|-------|--------|
| `iso` | Bootable ISO (hybrid BIOS/UEFI) |
| `raw` | Raw disk image (dd-able) |
| `qcow2` | QEMU/KVM virtual disk |
| `ova` | VMware OVA |
| `cloud` | Cloud provider image |
| `bootc` | OCI image for bootc-based deployment |
| `recovery-image` | Factory recovery image |

### `firstboot` Object

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `enabled` | boolean | yes | Whether `pulsar-firstboot` runs on first boot. |
| `seed_sources` | string[] | no | Ordered list of seed sources. First available source wins. |
| `tasks` | string[] | no | Ordered list of firstboot task names. |

**Seed Sources:**

| Source | Description |
|--------|-------------|
| `usb` | Reads `/boot/seed.yaml` from a connected USB device |
| `local-file` | Reads `/boot/firstboot.yaml` on the root filesystem |
| `cloud-metadata` | Queries cloud provider IMDS (AWS, GCP, Azure, OpenStack) |
| `api-pull` | Pulls seed from Pulsar provisioning API (requires network) |
| `ignition` | Reads a Coreos-compatible Ignition config |
| `manufacturing-preset` | Reads factory-programmed preset from `/etc/pulsar/factory.yaml` |

### `security` Object

| Field | Type | Values | Description |
|-------|------|--------|-------------|
| `secure_boot` | string | `required`, `optional`, `false` | Secure Boot enforcement level |
| `disk_encryption` | string | `required`, `supported`, `optional`, `false` | LUKS disk encryption level |
| `hardening_profile` | string | — | Named hardening profile. Applied by `pulsar-policy-agent` at build time. |
| `package_signing` | string | `required`, `optional`, `false` | Whether packages must be signed to install |
| `image_signing` | string | `required`, `optional`, `false` | Whether the image artifact must be signed |
| `sbom` | boolean | — | Generate and attach SBOM |
| `audit_logging` | string | `enabled`, `disabled` | Enable `auditd` |
| `selinux_or_apparmor` | string | `selinux`, `apparmor`, `none` | MAC system |
| `host_minimization` | boolean | — | Strip non-essential tools (Node edition) |

### `update` Object

| Field | Type | Values | Description |
|-------|------|--------|-------------|
| `strategy` | string | `staged-ab`, `curated-package`, `atomic-image` | Update delivery method |
| `pre_update_hooks` | string[] | — | Scripts run before update is applied |
| `post_update_hooks` | string[] | — | Scripts run after update before health check |
| `health_check_timeout_sec` | integer | — | Seconds to wait for health check to pass |
| `auto_rollback_on_failure` | boolean | — | Whether to automatically rollback on failed health check |
| `maintenance_window` | string | `none`, `optional`, `supported` | Update scheduling support |
| `snapshot_rollback` | string | `required`, `optional`, `false` | LVM/Btrfs snapshot before update (mutable editions) |
| `offline_cache` | string | `supported`, `false` | Air-gapped update from local cache |

---

## Role Manifest Schema

### Required Fields

| Field | Type | Description |
|-------|------|-------------|
| `name` | string | Role identifier. Used in `pulsar role enable <name>`. |
| `version` | string | Role manifest version. |
| `description` | string | Human-readable description. |
| `edition_compatibility` | string[] | Editions this role can be applied to. |

### Additive Model

Roles are **strictly additive**. Activating a role:
1. Installs `packages.include` packages
2. Enables `services.enable` units
3. Applies `sysctl` overrides
4. Applies `limits` overrides
5. Adds `firewall.allow` rules
6. Registers `firstboot_integration.tasks` in the firstboot pipeline

Roles cannot remove packages that were in the base edition profile unless explicitly listed in `packages.exclude`. The build system validates that `packages.exclude` does not conflict with the profile's `base_packages.required`.

### Compatibility Validation

The build system validates:
- `edition_compatibility` lists at least one valid edition
- `profile_min_version` is a valid version string
- No `packages.include` entry is in the edition's `base_packages.forbidden`

---

## Edition Profile Schema

The profile schema defines what image manifests are allowed to express for a given edition. It acts as a validation contract between image manifest authors and the build system.

### Key Constraint Fields

| Field | Behavior |
|-------|---------|
| `filesystem_mode` | If `filesystem_mode_overrideable: false`, all image manifests for this edition must use this mode |
| `base_packages.required` | Always present; manifests cannot exclude these |
| `base_packages.forbidden` | Never present; manifests cannot include these |
| `base_services.always_enabled` | Always enabled; manifests cannot disable these |
| `base_services.always_disabled` | Always disabled; manifests cannot enable these |
| `kernel_families` | Manifests may only select kernel families in this list |
| `allowed_arches` | Manifests may only target architectures in this list |
| `allowed_channels` | Manifests may only target channels in this list |
| `features_available` | Manifests may only use feature flags in this list |

---

## Validation Rules Summary

The `build/scripts/validate-manifest.sh` script enforces all of the following:

1. Manifest is valid YAML
2. Manifest validates against the JSON Schema (required fields, type checking, enum values)
3. `profile` field matches a known profile in `profiles/`
4. `arch` is in `profile.allowed_arches`
5. `channel` is in `profile.allowed_channels`
6. `filesystem.mode` matches `profile.filesystem_mode` (if not overrideable)
7. `kernel.family` is in `profile.kernel_families`
8. All `features` are in `profile.features_available`
9. No item in `packages.include` is in `profile.base_packages.forbidden`
10. No item in `packages.exclude` is in `profile.base_packages.required`
11. No item in `services.disable` is in `profile.base_services.always_enabled`

---

## Schema Evolution Policy

- **Non-breaking additions** (new optional fields): increment minor version in the `$id`, update schema file, update this doc
- **Breaking changes** (removing/renaming required fields, changing enum values): increment major version in the `$id`, maintain the old schema for one release cycle for migration, update this doc and ADR pack
- **New enum values** in `features`, `outputs`, or `arch`: treated as non-breaking if additive

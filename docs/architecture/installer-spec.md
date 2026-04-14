# PulsarOS — Installer Specification

This document defines all installer modes, the first-boot sequence, provisioning seed formats, and the provisioning pipeline for all PulsarOS editions.

---

## Installer Overview

PulsarOS ships a unified installer (`pulsar-installer`) that covers all deployment scenarios across all four editions. The same binary handles guided desktop installs, fully automated headless deployments, and factory provisioning.

---

## Installer Modes

### 1. Guided Mode

**Target:** Studio edition, Server edition first-time setup
**Interface:** Graphical (GTK-based) or TUI (text-based)
**Use case:** End-user laptop/desktop installation, single-server provisioning

**Flow:**

```
Boot ISO
  └── Boot menu: "Install PulsarOS Studio" / "Try without installing"
        └── Language selection
              └── Keyboard layout
                    └── Network setup (optional, for online mode)
                          └── Edition confirmation
                                └── Storage layout
                                      ├── Simple: use entire disk
                                      ├── Custom: partition editor
                                      └── Existing: alongside existing OS
                                            └── Account setup
                                                  └── Timezone / locale
                                                        └── Summary screen → Install
                                                              └── Progress
                                                                    └── Reboot → First-boot
```

**Storage layout options:**
- `whole-disk` — wipe and use entire disk
- `custom` — interactive partition editor (LVM optional)
- `beside` — dual-boot alongside existing partition (Studio only)

---

### 2. Expert Mode

**Target:** Advanced Server deployments, unusual storage configurations
**Interface:** TUI
**Use case:** Custom LVM/RAID setup, specific filesystem choices, manual partition alignment

Expert mode exposes all configuration options that Guided mode simplifies:

- Manual partition table type (MBR / GPT)
- Manual LVM VG/LV layout
- Filesystem selection per partition (ext4, xfs, btrfs)
- LUKS encryption per partition
- Custom kernel cmdline additions
- Network bonding / VLAN configuration
- Custom repo source during install

---

### 3. Unattended Mode (Preseed)

**Target:** Server, Node bulk deployments; CI/CD provisioning
**Interface:** Headless (no UI)
**Use case:** Rack deployments, VM provisioning, PXE boot, CI image bake

**Activation:** Kernel cmdline parameter `pulsar.preseed=<source>`

Sources:
- `file:///path/to/preseed.yaml` — local file (e.g. mounted ISO or USB)
- `http://provisioning.internal/preseed.yaml` — HTTP URL
- `tftp://tftp.internal/preseed.yaml` — TFTP (for PXE environments)

**Preseed YAML format:**

```yaml
# preseed.yaml — PulsarOS unattended installer seed
edition: server
arch: x86_64
channel: stable
locale: en_US.UTF-8
timezone: Europe/Istanbul
keyboard: us

network:
  method: static        # dhcp | static | bond
  interface: eth0
  address: 192.168.1.10
  netmask: 255.255.255.0
  gateway: 192.168.1.1
  dns:
    - 8.8.8.8
    - 1.1.1.1

storage:
  layout: whole-disk    # whole-disk | lvm | custom
  device: /dev/sda
  filesystem: xfs
  encrypt: false

accounts:
  admin:
    username: admin
    password_hash: "$6$salt$hash"   # SHA-512 crypt hash
    ssh_authorized_keys:
      - "ssh-ed25519 AAAA... admin@bastion"

pulsar:
  update_channel: stable
  roles:
    - database

reboot_after_install: true
```

**Gate:** Preseed is validated against the preseed schema before install begins. Invalid preseed aborts with a clear error.

---

### 4. Recovery Mode

**Target:** All editions
**Interface:** Minimal shell or guided recovery TUI
**Use case:** System repair, password reset, partition recovery, factory reset

**Activation:**
- Hold recovery key combination at boot (if accessible)
- Boot from recovery USB or recovery partition
- `pulsar recovery` command from a running system

**Recovery actions:**

| Action | Description |
|--------|-------------|
| `rescue-shell` | Drop to root shell with original filesystems mounted |
| `reset-admin-password` | Reset admin user password without full wipe |
| `reinstall-packages` | Reinstall all packages from channel |
| `factory-reset` | Wipe data partitions and re-run firstboot |
| `rollback` | Force rollback to previous A/B partition (immutable editions) |
| `fsck` | Run filesystem check on all partitions |
| `export-logs` | Export system logs to USB for remote diagnosis |

---

### 5. Air-Gapped Mode

**Target:** Server, Edge deployments in secure environments
**Interface:** Guided or Unattended
**Use case:** Classified networks, industrial control systems, offline datacenters

**Key differences from standard modes:**
- Package source is a local mirror or USB-loaded repo (no internet required)
- Update agent configured for air-gapped repo polling
- Preseed may reference `file://` or local IP repo sources
- Signing key verification uses offline copy of `repos/keys/`

**Air-gapped repo setup:** See Release Engineering Spec for offline mirror provisioning.

---

## First-Boot Sequence

`pulsar-firstboot` runs exactly once on the first successful boot after installation. It is controlled by a systemd unit that self-disables after completion.

### Systemd Integration

```
Unit: pulsar-firstboot.service
Type: oneshot
RemainAfterExit: yes
After: network-online.target
Before: display-manager.service (Studio only)
Condition: PathExists=!/var/lib/pulsar/firstboot.done
```

### Seed Resolution Order

`pulsar-firstboot` tries seed sources in the order defined in the manifest's `firstboot.seed_sources`. For each source:

1. Check if source is available (USB inserted, network reachable, file exists)
2. Parse seed YAML
3. Validate seed against seed schema
4. Apply seed tasks

If no seed source provides a value for a required task, `pulsar-firstboot` falls back to interactive prompts (if a TTY is available) or uses built-in defaults.

### First-Boot Tasks

Tasks run in the order defined in `manifest.firstboot.tasks`. Each task is idempotent.

| Task | Description | Required |
|------|-------------|---------|
| `hostname` | Set system hostname from seed or prompt | Yes |
| `locale` | Set locale and language (Studio) | Studio |
| `timezone` | Set timezone | Yes |
| `keyboard-layout` | Set keyboard layout (Studio/TUI) | Studio |
| `admin-user` | Create or configure admin account | Yes |
| `ssh-key` | Inject authorized SSH keys | Yes |
| `channel-config` | Configure update channel and repo | Yes |
| `network-config` | Apply static/bond/VLAN network config | Server |
| `storage-config` | Extend partitions, add LVM volumes | Optional |
| `disk-expand` | Expand root partition to fill available space | Yes |
| `enterprise-auth-config` | Configure SSSD for AD/LDAP | Optional |
| `role-activation` | Activate roles listed in seed | Optional |
| `telemetry-opt` | Register telemetry opt-in/out decision | Yes |
| `developer-mode-prompt` | Ask about developer mode (Studio) | Studio |
| `node-labels` | Set Kubernetes node labels (Node) | Node |
| `db-init` | Initialize PostgreSQL data directory | Role: database |
| `db-user-create` | Create DB users from seed | Role: database |
| `db-backup-config` | Configure backup client | Role: database |

### First-Boot Completion

On successful completion:
1. `pulsar-firstboot` writes `/var/lib/pulsar/firstboot.done`
2. Unit self-disables via `systemctl disable pulsar-firstboot.service`
3. System log entry written to journald
4. Optional: completion webhook fired (if `api-pull` seed source was used)

On failure:
1. Failed task is logged to journald with full error
2. `pulsar-firstboot` exits non-zero
3. systemd marks the unit as failed
4. System boots to a degraded state with a visible warning
5. User can re-run `pulsar firstboot --resume` to retry from the failed task

---

## Provisioning Seed Formats

### USB Seed

A USB device with `seed.yaml` at the root. Detected automatically if present at firstboot.

```
USB/
├── seed.yaml           Primary seed file
└── keys/
    └── admin.pub       SSH public key (referenced from seed.yaml)
```

### API Pull Seed

`pulsar-firstboot` calls:
```
GET https://provisioning.pulsaros.internal/v1/seed?token={TOKEN}
Authorization: Bearer {TOKEN}
```

Returns seed JSON or YAML. Token is injected via `manufacturing-preset` or cloud metadata.

### Cloud Metadata Seed

Reads standard cloud provider metadata:

| Provider | Metadata URL |
|----------|-------------|
| AWS | `http://169.254.169.254/latest/user-data` |
| GCP | `http://metadata.google.internal/computeMetadata/v1/instance/attributes/user-data` |
| Azure | `http://169.254.169.254/metadata/instance?api-version=2021-02-01` |
| OpenStack | `http://169.254.169.254/openstack/latest/user_data` |

### Ignition Seed (Node Edition)

Node edition supports Coreos-compatible Ignition v3 config at `/boot/ignition.json`. Ignition config is parsed by `pulsar-firstboot` and mapped to Pulsar firstboot tasks.

### Manufacturing Preset

Pre-programmed at the factory. Stored at `/etc/pulsar/factory.yaml`. Read-only after first boot. Used for OEM customization, pre-registered SSH keys, and license tokens.

---

## Installer Package: `pulsar-installer`

Source: `packages/pulsar-installer/`

Key components:

| Component | Description |
|-----------|-------------|
| `pulsar-installer-gui` | GTK graphical installer frontend |
| `pulsar-installer-tui` | Ncurses TUI installer frontend |
| `pulsar-installer-core` | Shared backend: partition, install, configure |
| `pulsar-installer-preseed` | Preseed YAML parser and validator |
| `pulsar-installer-recovery` | Recovery mode actions |

---

## PXE Boot Support

Server and Node editions support PXE network boot for unattended install:

1. DHCP assigns IP + next-server + filename
2. Client fetches iPXE or GRUB netboot image via TFTP
3. netboot image fetches kernel + initrd via HTTP
4. Kernel cmdline includes `pulsar.preseed=http://...` pointing to preseed server
5. Installer runs in unattended mode using the fetched preseed

PXE boot configuration templates: `sdk/templates/pxe/`

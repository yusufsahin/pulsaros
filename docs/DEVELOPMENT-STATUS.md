# PulsarOS — Development Status & Cursor Handoff

Bu belge PulsarOS projesinin mevcut durumunu, yapılanları ve kalan geliştirme işlerini özetler.
Cursor bu belgeyi okuyarak projeyi kaldığı yerden devam ettirebilir.

---

## Mevcut Durum (Tamamlanan)

### Repo İskeleti

Tüm dizin yapısı `c:/Projects/linux/` altında oluşturulmuştur.

```
pulsaros/
  docs/architecture/   docs/adr/   docs/security/   docs/release/   docs/operations/
  build/scripts/   build/pipelines/   build/images/   build/signing/
  platform/base/   platform/security/   platform/branding/   platform/common/
  profiles/edge/   profiles/node/   profiles/server/   profiles/studio/   profiles/roles/
  hardware/x86_64/   hardware/arm64/   hardware/rpi/   hardware/vmware/   hardware/generic-cloud/
  packages/pulsar-cli/   packages/pulsar-update-agent/   packages/pulsar-installer/
  packages/pulsar-firstboot/   packages/pulsar-recovery/   packages/pulsar-policy-agent/
  images/   repos/   sdk/schemas/   tests/   labs/
```

### Dokümanlar (Tümü Tamamlandı)

| Dosya | İçerik |
|-------|--------|
| [docs/adr/ADR-PACK-v2.md](adr/ADR-PACK-v2.md) | ADR-001–ADR-015: ürün modeli, edition stratejisi, filesystem, LFS rolü, teknik hatlar, paket yöneticisi, kanal modeli, manifest modeli, kernel, init, OTA, containerd, signing, CI, SBOM |
| [docs/architecture/repo-skeleton-v1.md](architecture/repo-skeleton-v1.md) | Annotated dizin ağacı, ownership tablosu, isimlendirme kuralları |
| [docs/architecture/schema-spec.md](architecture/schema-spec.md) | image-manifest / role-manifest / profile şemalarının alan-alan referansı, kısıt kuralları, şema evrim politikası |
| [docs/architecture/installer-spec.md](architecture/installer-spec.md) | Guided / Expert / Unattended / Recovery / Air-gapped installer akışları, firstboot görev sırası, seed format referansı |
| [docs/release/build-pipeline-spec.md](release/build-pipeline-spec.md) | 11 aşamalı CI/CD pipeline, artifact matrisi (edition × arch × format), channel promotion gate'leri |
| [docs/release/release-engineering-spec.md](release/release-engineering-spec.md) | Versiyon formatı (YY.MM), kanal modeli, hotfix süreci, EOL politikası, yükseltme yolları |
| [docs/security/security-baseline-spec.md](security/security-baseline-spec.md) | İmzalama altyapısı, key hierarchy, dm-verity, edition başına hardening checklist, SBOM gereksinimleri, CVE SLA, audit logging |

### Manifest ve Şema Dosyaları (Tümü Tamamlandı)

| Dosya | İçerik |
|-------|--------|
| [profiles/edge/manifest.yaml](../profiles/edge/manifest.yaml) | Edge ARM64 RPi — immutable, A/B rootfs, watchdog, OTA |
| [profiles/node/manifest.yaml](../profiles/node/manifest.yaml) | Node x86_64 — immutable, containerd, kubelet, zero-downtime-drain |
| [profiles/server/manifest.yaml](../profiles/server/manifest.yaml) | Server x86_64 — mutable, LTS, LUKS, enterprise-auth |
| [profiles/studio/manifest.yaml](../profiles/studio/manifest.yaml) | Studio GNOME x86_64 — mutable, Flatpak, developer-mode |
| [profiles/roles/database.yaml](../profiles/roles/database.yaml) | PostgreSQL rolü — sysctl tuning, firewall, backup client |
| [sdk/schemas/image-manifest.schema.json](../sdk/schemas/image-manifest.schema.json) | Image manifest JSON Schema (draft 2020-12) |
| [sdk/schemas/role-manifest.schema.json](../sdk/schemas/role-manifest.schema.json) | Role manifest JSON Schema |
| [sdk/schemas/profile.schema.json](../sdk/schemas/profile.schema.json) | Edition profile JSON Schema |

### Build Scriptleri — Stub (Tamamlandı, Implementasyon Bekliyor)

| Dosya | Durum |
|-------|-------|
| [build/scripts/validate-manifest.sh](../build/scripts/validate-manifest.sh) | **Çalışır** — `pip3 install jsonschema pyyaml` sonrası kullanılabilir |
| [build/scripts/build-image.sh](../build/scripts/build-image.sh) | Stub — TODO marker'larla iskelet var |
| [build/scripts/sign-artifacts.sh](../build/scripts/sign-artifacts.sh) | Stub — cosign ve minisign entegrasyonu bekliyor |

---

## Kalan Geliştirme İşleri

Aşağıdaki tablo her epik için kalan işleri, önceliklerini ve bağımlılıklarını listeler.

### P0 — Kritik Yol (MVP için gerekli)

---

#### EPIC-1: Core Platform

**Hedef:** `platform/` altında tüm editionların ortak kullandığı base katmanı tanımlamak.

| Görev | Dosya/Konum | Notlar |
|-------|-------------|--------|
| Base paket listesi tanımla | `platform/base/packages.yaml` | Tüm editionlarda zorunlu paketlerin listesi |
| Profile resolver yaz | `platform/common/profile-resolver.py` | Manifest + profile + hardware overlay'i birleştiren araç |
| Hardware overlay resolver | `platform/common/hw-overlay-resolver.sh` | `hardware/<platform>/` altını okuyup kernel config üretir |
| Channel resolver | `platform/common/channel-resolver.py` | Channel → repo URL mapping |
| Release metadata generator | `platform/common/release-metadata.py` | `release.json` üretir; alanlar için [schema-spec.md](architecture/schema-spec.md) bakılsın |
| Base security policy dosyaları | `platform/security/` | audit rules, PAM config, sysctl baseline |

**Başlangıç noktası:**
```bash
# Profile resolver input/output:
# Input:  profiles/server/manifest.yaml + platform/base/packages.yaml + hardware/x86_64/kernel.config
# Output: resolved-manifest.json (fully merged, no references)
python3 platform/common/profile-resolver.py \
  --manifest profiles/server/manifest.yaml \
  --output /tmp/resolved.json
```

---

#### EPIC-2: Image Manifest Validation Engine

**Hedef:** `build/scripts/validate-manifest.sh` tam çalışır hale getirmek.

| Görev | Dosya/Konum | Notlar |
|-------|-------------|--------|
| Profile constraint loader | `build/scripts/validate-manifest.sh` içine ekle | Profile YAML'ı okuyup `allowed_arches`, `base_packages.required` vb. kontrolleri uygula |
| Role compatibility validation | `build/scripts/validate-manifest.sh` içine ekle | `edition_compatibility` kontrolü |
| CI gate olarak entegre et | `build/pipelines/ci.yaml` | Her PR'da tüm manifest'ler validate edilmeli |
| Validation hata raporu formatı | çıktı formatını sabitle | JSON veya human-readable; CI'da machine-readable tercih edilir |

**Mevcut durum:** Betik çalışır, YAML syntax + temel JSON Schema kontrolü var. Profile constraint checker TODO olarak işaretlenmiş.

**Test komutu:**
```bash
./build/scripts/validate-manifest.sh profiles/server/manifest.yaml
./build/scripts/validate-manifest.sh --all
./build/scripts/validate-manifest.sh --role profiles/roles/database.yaml
```

---

#### EPIC-3: Pulsar CLI

**Hedef:** `packages/pulsar-cli/` altında `pulsar` komut satırı aracını yazmak.

**Dil önerisi:** Go veya Python (Go tercih edilir — tek binary, hızlı, kolay deploy).

| Komut Grubu | Alt Komutlar | Notlar |
|-------------|-------------|--------|
| `pulsar search` | `search <term>` | Upstream paket yöneticisini wrap et |
| `pulsar install` | `install <pkg>` | İmza kontrolü zorunlu |
| `pulsar remove` | `remove <pkg>` | Base paketleri kaldırma engeli |
| `pulsar update` | `update` | Channel'a göre güncelleme; maintenance window desteği |
| `pulsar rollback` | `rollback` | Track A: paket snapshot; Track B: A/B partition revert |
| `pulsar channel` | `current`, `switch <ch>`, `set-mirror <url>` | `repos/channels/*.yaml` okur |
| `pulsar role` | `list`, `enable <role>`, `disable <role>`, `status` | `profiles/roles/` okur |
| `pulsar image` | `status`, `version`, `verify` | Track B edition'lar için |
| `pulsar system` | `info`, `check`, `logs` | Edition, version, channel, arch bilgisi |
| `pulsar diag` | `report`, `collect-logs` | Support bundle üretimi |

**Komut çıktı formatı:** Varsayılan human-readable, `--json` flag ile machine-readable.

**Yapı önerisi:**
```
packages/pulsar-cli/
  cmd/
    pulsar/
      main.go
  internal/
    channel/      channel.go    — repos/channels/*.yaml okur
    role/         role.go       — profiles/roles/*.yaml okur
    pkg/          pkg.go        — upstream paket yöneticisi facade
    update/       update.go     — güncelleme ve rollback mantığı
    image/        image.go      — immutable image durum sorgusu
    system/       system.go     — /etc/pulsar/release.json okur
  go.mod
  go.sum
  Makefile
```

---

#### EPIC-4: Build System — Track A (Server / Studio)

**Hedef:** Server ve Studio için çalışan ISO / QCOW2 üretimi.

| Görev | Dosya | Notlar |
|-------|-------|--------|
| Manifest → package list çözümleme | `build/scripts/build-image.sh` Stage 2 | `debootstrap` veya `dnf` ile |
| Chroot tabanlı image composition | `build/scripts/build-image.sh` Stage 4 | `mkosi` veya özel chroot scripti |
| ISO üretimi | `build/scripts/build-image.sh` Stage 5 | `xorriso` — hybrid BIOS/UEFI |
| QCOW2 üretimi | `build/scripts/build-image.sh` Stage 5 | `qemu-img convert` |
| OVA üretimi | `build/scripts/build-image.sh` Stage 5 | `ovftool` veya elle OVF paketleme |
| Smoke boot testi | `tests/boot/server-boot.sh` | QEMU ile otomatik boot |

**Hangi araç seçilmeli?**
- `mkosi` (systemd projesi): modern, manifest-driven, nativedeki initrd'yi halleder → **önerilir**
- `debootstrap` + chroot: daha elle kontrol, daha iyi anlaşılır

**mkosi entegrasyonu:**
```
build/images/server-minimal-x86_64.mkosi   ← mkosi profil dosyası
```
Build scripti bunu okuyarak `mkosi build` çağırır.

---

#### EPIC-5: Build System — Track B (Edge / Node)

**Hedef:** Edge ve Node için A/B rootfs raw image üretimi.

| Görev | Dosya | Notlar |
|-------|-------|--------|
| A/B partition layout oluştur | `build/scripts/build-image.sh` Stage 4 | `sfdisk` ile GPT + A/B root partition |
| dm-verity hash tree üret | Stage 4 sonu | `veritysetup format` |
| Root hash'i kernel cmdline'a göm | Stage 5 | grub.cfg veya u-boot env |
| RPi için U-Boot config | `hardware/rpi/` | config.txt, cmdline.txt |
| bootc OCI image üretimi | Stage 5 | `podman build` + `bootc` |
| Recovery image | Stage 5 | minimal raw + seed template |
| Node QCOW2 testi | `tests/boot/node-boot.sh` | QEMU + kubelet check |

---

#### EPIC-6: Firstboot (`pulsar-firstboot`)

**Hedef:** `packages/pulsar-firstboot/` altında firstboot servisi.

| Görev | Notlar |
|-------|--------|
| Seed source parser | USB, local-file, cloud-metadata, api-pull, ignition — sıralı dene |
| Seed YAML schema validation | `sdk/schemas/` altına seed şeması ekle |
| Task runner | Her task idempotent, başarısız task'ta resume desteği |
| Tüm firstboot task'larını implemente et | Bkz. [installer-spec.md](architecture/installer-spec.md) — Task tablosu |
| `pulsar-firstboot.service` systemd unit | `packages/pulsar-firstboot/pulsar-firstboot.service` |
| Completion marker | `/var/lib/pulsar/firstboot.done` |
| Role activation task | `profiles/roles/*.yaml` okuyarak `pulsar role enable` çağırır |

**Başlangıç için öncelikli task'lar:** `hostname`, `admin-user`, `ssh-key`, `channel-config`, `disk-expand`

---

### P1 — Önemli (İlk release için)

---

#### EPIC-7: Kalan Rol Manifestleri

`profiles/roles/database.yaml` referans olarak var. Diğer roller:

| Rol | Dosya | Edition |
|-----|-------|---------|
| `storage` | `profiles/roles/storage.yaml` | server |
| `virtualization` | `profiles/roles/virtualization.yaml` | server |
| `kiosk` | `profiles/roles/kiosk.yaml` | edge |
| `gateway` | `profiles/roles/gateway.yaml` | edge, server |
| `devworkstation` | `profiles/roles/devworkstation.yaml` | studio |

Her rol `database.yaml` yapısını takip etmeli ve `sdk/schemas/role-manifest.schema.json`'a uygun olmalı.

---

#### EPIC-8: Hardware Overlay Dosyaları

`hardware/` altında placeholder dizinler var, içerik yok:

| Dosya | İçerik |
|-------|--------|
| `hardware/x86_64/kernel.config` | Server/Node/Studio için kernel config delta |
| `hardware/x86_64/kernel-desktop.config` | Studio için genişletilmiş driver desteği |
| `hardware/arm64/kernel.config` | Generic ARM64 |
| `hardware/rpi/kernel.config` | Raspberry Pi — bcm2835 specific |
| `hardware/rpi/dtb-overlays/` | RPi device tree overlay dosyaları |
| `hardware/vmware/kernel.config` | VMware paravirt sürücüleri |
| `hardware/generic-cloud/kernel.config` | virtio_net, virtio_blk, cloud-init hooks |

Format: Linux kernel `.config` fragment — yalnızca delta satırlar, tam config değil.

---

#### EPIC-9: Test Paketi

| Test | Dosya | Araç |
|------|-------|------|
| Schema validation CI testi | `tests/smoke/validate-all-manifests.sh` | `validate-manifest.sh --all` çağırır |
| Server boot testi | `tests/boot/server-boot.sh` | QEMU x86_64, 3 dakika timeout |
| Node boot testi | `tests/boot/node-boot.sh` | QEMU x86_64 + kubelet readiness check |
| Edge boot testi | `tests/boot/edge-boot.sh` | QEMU arm64 |
| Server unattended install | `tests/install/server-unattended.sh` | Preseed + QEMU |
| Update testi | `tests/update/update-and-verify.sh` | v1 → v2, sürüm doğrula |
| Rollback testi | `tests/rollback/ab-rollback.sh` | Health check fail → auto rollback |
| Security baseline check | `tests/security/baseline-check.sh` | SSH config, firewall, open port taraması |

---

#### EPIC-10: Signing Pipeline

`build/scripts/sign-artifacts.sh` stub halinde. Tam implementasyon:

| Adım | Araç | Notlar |
|------|------|--------|
| cosign kurulum | CI runner | `cosign` binary kurulu olmalı |
| KMS entegrasyonu | ortam değişkeni | `COSIGN_KEY=gcpkms://...` veya `COSIGN_KEY=awskms://...` |
| Image signing | `cosign sign-blob` | Her artifact için `.sig` dosyası üret |
| SBOM attachment | `cosign attest` | `--type spdxjson` |
| Release JSON signing | `minisign -S` | `MINISIGN_KEY` ortam değişkeni |
| Verify gates | CI'da post-sign verify | Her imzadan hemen sonra doğrula |

---

#### EPIC-11: CI Pipeline Dosyaları

`build/pipelines/` boş. İçerik:

| Dosya | İçerik |
|-------|--------|
| `build/pipelines/ci.yaml` | Her commit: manifest validation + smoke boot test |
| `build/pipelines/nightly.yaml` | Gece: full regression (install + update + rollback + security) |
| `build/pipelines/release.yaml` | Promotion: signing + mirror publish |

Pipeline adımları `build/scripts/` içindeki scriptleri çağırmalı — inline shell olmamalı.

---

### P2 — Gelecek Faz

| Görev | Notlar |
|-------|--------|
| Server atomic variant | ADR-003 — Phase 2 |
| Studio hybrid (Flatpak + immutable base) | ADR-003 — Phase 2 |
| Delta OTA protocol (Track B) | ADR-011 — Phase 2 |
| arm64 Server + Studio | ADR-002 |
| Enterprise portal (web) | MVP dışı |
| Customer overlay marketplace | MVP dışı |
| Advanced policy engine | MVP dışı |

---

## Geliştirme Ortamı Kurulumu

```bash
# 1. Bağımlılıklar (Debian/Ubuntu build host)
sudo apt-get install -y \
  python3 python3-pip \
  qemu-system-x86 qemu-system-arm \
  mkosi \
  cosign \
  xorriso \
  debootstrap \
  dosfstools e2fsprogs \
  jq

pip3 install jsonschema pyyaml

# 2. Manifest validation çalıştır (şu anda hazır)
./build/scripts/validate-manifest.sh --all

# 3. Tek manifest validate et
./build/scripts/validate-manifest.sh profiles/server/manifest.yaml

# 4. Build (stub — gerçek implementation sonrası)
./build/scripts/build-image.sh --manifest profiles/server/manifest.yaml --format iso --channel dev
```

---

## Bileşen Bağımlılık Haritası

```
JSON Schemas (sdk/schemas/)
    └── validate-manifest.sh     ← şu an çalışır
          └── CI pipeline         ← EPIC-11
                └── build-image.sh  ← EPIC-4 / EPIC-5
                      ├── pulsar-firstboot  ← EPIC-6
                      ├── pulsar-cli        ← EPIC-3
                      └── sign-artifacts.sh ← EPIC-10
```

**Kritik yol:** JSON Schemas → validate-manifest → build-image → smoke boot tests → release

---

## Dosya İsimlendirme Kuralları (Özet)

| Varlık | Kural | Örnek |
|--------|-------|-------|
| Image manifest name | `{edition}-{variant}-{arch}` | `server-minimal-x86_64` |
| Rol adı | lowercase, tire | `database`, `kiosk-lockdown` |
| Kanal | lowercase | `stable`, `lts` |
| Versiyon | `YY.MM` veya `YY.MM-LTS` | `26.10`, `28.04-LTS` |
| Schema dosyası | `{type}.schema.json` | `image-manifest.schema.json` |
| Build scripti | `{fiil}-{nesne}.sh` | `build-image.sh` |
| ADR ID | `ADR-NNN` (3 haneli) | `ADR-016` |
| Test scripti | `{konu}-{test-tipi}.sh` | `server-boot.sh` |

---

## Kritik Tasarım Kuralları (Cursor İçin Hatırlatma)

1. **Track A vs Track B her zaman ayrı kod yolu** — Server/Studio (mutable) ile Edge/Node (immutable) build pipeline'ları ayrıdır. Birini değiştirince diğerini etkileme.
2. **Role'ler additive** — Bir rol hiçbir zaman edition'ın `base_packages.required` listesinden paket çıkaramaz.
3. **Private key repo'ya girmez** — `repos/keys/` sadece public key içerir.
4. **Schema değişikliği = versiyon bump** — Breaking change'de `$id` içindeki `/v1` → `/v2` olur.
5. **Build scripti logic içermez** — `build/scripts/*.sh` dispatch eder, iş yapmaz. İş EPIC'lerin araçlarında olur.
6. **`labs/` → `platform/` geçişi ADR gerektirir** — Labs deneysel, direkt merge olmaz.
7. **Her manifest validate edilmeli** — CI'da `validate-manifest.sh --all` zorunlu gate.

---

## Referans Belgeler

| Belge | Ne Zaman Okunmalı |
|-------|------------------|
| [ADR Pack v2](adr/ADR-PACK-v2.md) | Bir tasarım kararı alınmadan önce |
| [Schema Spec](architecture/schema-spec.md) | Manifest alanı eklemeden/değiştirmeden önce |
| [Build Pipeline Spec](release/build-pipeline-spec.md) | CI adımı yazarken |
| [Installer Spec](architecture/installer-spec.md) | pulsar-firstboot veya installer kodu yazarken |
| [Release Engineering Spec](release/release-engineering-spec.md) | Versiyon/kanal işi yaparken |
| [Security Baseline Spec](security/security-baseline-spec.md) | Güvenlik kontrolü, signing veya hardening eklerken |
| [Repo Skeleton v1](architecture/repo-skeleton-v1.md) | Yeni dosya nereye gider? sorusunda |

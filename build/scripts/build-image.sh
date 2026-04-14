#!/bin/sh
# build-image.sh — PulsarOS image build entry point
#
# Reads a manifest file, resolves profile and hardware overlays,
# invokes the appropriate composition toolchain, and produces output artifacts.
#
# Usage:
#   build-image.sh --manifest <path> [OPTIONS]
#   build-image.sh --profile <name> --arch <arch> --format <format> [OPTIONS]
#
# Options:
#   --manifest <path>     Path to image manifest YAML (required if not using --profile)
#   --profile <name>      Edition profile: edge, node, server, studio
#   --arch <arch>         Target architecture: x86_64, arm64, rpi
#   --format <format>     Output format: iso, raw, qcow2, ova, bootc, recovery-image
#                         Can be specified multiple times
#   --channel <channel>   Release channel: dev, beta, stable, lts (default: dev)
#   --output-dir <dir>    Directory for output artifacts (default: ./dist)
#   --sign                Sign artifacts after build (requires signing key access)
#   --sbom                Generate SBOM after composition
#   --no-validate         Skip manifest validation (NOT for release builds)
#   --dry-run             Print resolved build plan without executing
#   --help                Show this help

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# --- Defaults ---
MANIFEST=""
PROFILE=""
ARCH=""
FORMATS=""
CHANNEL="dev"
OUTPUT_DIR="$REPO_ROOT/dist"
SIGN=false
SBOM=false
VALIDATE=true
DRY_RUN=false

# --- Argument parsing ---
while [ $# -gt 0 ]; do
  case "$1" in
    --manifest)   MANIFEST="$2";    shift 2 ;;
    --profile)    PROFILE="$2";     shift 2 ;;
    --arch)       ARCH="$2";        shift 2 ;;
    --format)     FORMATS="$FORMATS $2"; shift 2 ;;
    --channel)    CHANNEL="$2";     shift 2 ;;
    --output-dir) OUTPUT_DIR="$2";  shift 2 ;;
    --sign)       SIGN=true;        shift   ;;
    --sbom)       SBOM=true;        shift   ;;
    --no-validate) VALIDATE=false;  shift   ;;
    --dry-run)    DRY_RUN=true;     shift   ;;
    --help)       grep '^#' "$0" | grep -v '#!/' | sed 's/^# \{0,2\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

# --- Resolve manifest ---
if [ -z "$MANIFEST" ] && [ -n "$PROFILE" ]; then
  MANIFEST="$REPO_ROOT/profiles/$PROFILE/manifest.yaml"
fi

if [ -z "$MANIFEST" ]; then
  echo "ERROR: --manifest or --profile is required" >&2
  exit 1
fi

if [ ! -f "$MANIFEST" ]; then
  echo "ERROR: Manifest not found: $MANIFEST" >&2
  exit 1
fi

# --- Stage 1: Manifest validation ---
if [ "$VALIDATE" = true ]; then
  echo "[1/7] Validating manifest: $MANIFEST"
  "$SCRIPT_DIR/validate-manifest.sh" "$MANIFEST"
else
  echo "[1/7] Skipping manifest validation (--no-validate)"
fi

# --- Parse manifest fields (requires yq or python) ---
# TODO: implement a proper manifest parser
# For now, use python as a fallback since it's universally available
_manifest_field() {
  python3 -c "
import sys, yaml
with open('$MANIFEST') as f:
    m = yaml.safe_load(f)
keys = '$1'.split('.')
val = m
for k in keys:
    val = val.get(k, '')
print(val if val else '')
"
}

IMAGE_NAME=$(_manifest_field "name")
IMAGE_VERSION=$(_manifest_field "version")
IMAGE_ARCH="${ARCH:-$(_manifest_field "arch")}"
IMAGE_CHANNEL="${CHANNEL:-$(_manifest_field "channel")}"
IMAGE_PROFILE=$(_manifest_field "profile")
IMAGE_FS_MODE=$(_manifest_field "filesystem.mode")

if [ -z "$IMAGE_NAME" ]; then
  echo "ERROR: Could not parse 'name' from manifest" >&2
  exit 1
fi

echo ""
echo "  Image:    $IMAGE_NAME"
echo "  Version:  $IMAGE_VERSION"
echo "  Profile:  $IMAGE_PROFILE"
echo "  Arch:     $IMAGE_ARCH"
echo "  Channel:  $IMAGE_CHANNEL"
echo "  FS Mode:  $IMAGE_FS_MODE"
echo "  Outputs:  ${FORMATS:-<from manifest>}"
echo ""

if [ "$DRY_RUN" = true ]; then
  echo "[dry-run] Build plan resolved. Exiting without building."
  exit 0
fi

# --- Stage 2: Dependency resolution ---
echo "[2/7] Resolving package dependencies..."
# TODO: Invoke upstream package manager to resolve dependency graph
# Output: $BUILD_DIR/package-list.lock
# Example (Debian-based):
#   debootstrap --print-debs --include=$(package_list) $SUITE $BUILD_DIR
# Example (RPM-based):
#   dnf -y --installroot=$BUILD_DIR install $(package_list) --downloadonly

BUILD_DIR="$OUTPUT_DIR/build/$IMAGE_NAME"
mkdir -p "$BUILD_DIR"
echo "  TODO: implement dependency resolution" > "$BUILD_DIR/package-list.lock"
echo "  [stub] Dependency resolution placeholder written to $BUILD_DIR/package-list.lock"

# --- Stage 3: Package fetch ---
echo "[3/7] Fetching packages..."
# TODO: Download and verify packages from channel repo
# All packages must be signature-verified before use
echo "  [stub] Package fetch not yet implemented"

# --- Stage 4: Image composition ---
echo "[4/7] Composing image root filesystem..."
# Dispatch to the appropriate composition tool based on FS mode
if [ "$IMAGE_FS_MODE" = "immutable" ]; then
  echo "  [stub] Track B (immutable): would invoke mkosi or custom image composer"
  # TODO: Call immutable image composition tool
  # Tools: mkosi, mkimage, or custom A/B composer
else
  echo "  [stub] Track A (mutable): would invoke debootstrap or dnf buildroot"
  # TODO: Call mutable image composition tool
fi

# --- Stage 5: Image packaging ---
echo "[5/7] Packaging output artifacts..."
mkdir -p "$OUTPUT_DIR"
# TODO: Convert root filesystem to each requested output format
# Format dispatch:
#   iso:            xorriso --outdev $OUTPUT_DIR/$IMAGE_NAME-$IMAGE_VERSION-$IMAGE_ARCH.iso
#   raw:            truncate/mkfs/rsync
#   qcow2:          qemu-img convert -O qcow2 raw.img out.qcow2
#   ova:            ovftool
#   bootc:          buildah/podman
#   recovery-image: minimal raw + seed template
echo "  [stub] Output format packaging not yet implemented"
echo "  Expected artifact: $OUTPUT_DIR/${IMAGE_NAME}-${IMAGE_VERSION}-${IMAGE_ARCH}.iso"

# --- Stage 6: SBOM ---
if [ "$SBOM" = true ]; then
  echo "[6/7] Generating SBOM..."
  # TODO: syft scan $BUILD_DIR/rootfs --output spdx-json > $OUTPUT_DIR/$IMAGE_NAME-$IMAGE_VERSION-$IMAGE_ARCH.sbom.spdx.json
  echo "  [stub] SBOM generation not yet implemented"
else
  echo "[6/7] Skipping SBOM (use --sbom to enable)"
fi

# --- Stage 7: Signing ---
if [ "$SIGN" = true ]; then
  echo "[7/7] Signing artifacts..."
  "$SCRIPT_DIR/sign-artifacts.sh" --artifact "$OUTPUT_DIR/${IMAGE_NAME}-${IMAGE_VERSION}-${IMAGE_ARCH}"
else
  echo "[7/7] Skipping signing (use --sign to enable)"
fi

echo ""
echo "Build complete: $OUTPUT_DIR"
echo "NOTE: This script is a stub. See TODO markers for implementation points."

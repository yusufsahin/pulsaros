#!/bin/sh
# sign-artifacts.sh — PulsarOS artifact signing pipeline
#
# Signs image artifacts, SBOM files, and release metadata.
# Calls cosign for image/SBOM signing and minisign for release metadata.
#
# Usage:
#   sign-artifacts.sh --artifact <path-without-extension>
#   sign-artifacts.sh --release-json <path>
#   sign-artifacts.sh --verify <artifact>
#
# Options:
#   --artifact <path>     Base artifact path (signs .iso, .qcow2, .raw, .ova if they exist)
#   --sbom <path>         SBOM file to attach as cosign attestation
#   --release-json <path> release.json to sign with minisign
#   --verify <path>       Verify signatures on artifact instead of signing
#   --key-id <id>         Signing key identifier (HSM slot, KMS key ID, or keyring ID)
#   --public-keys-dir <d> Directory containing public keys for verification (default: repos/keys)
#   --help                Show this help
#
# Environment variables:
#   COSIGN_KEY            Path to cosign private key or KMS URI (e.g., gcpkms://...)
#   MINISIGN_KEY          Path to minisign private key
#   COSIGN_PASSWORD       Password for cosign private key (if file-based)
#   TIMESTAMP_SERVER      RFC 3161 timestamp server URL

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# --- Defaults ---
ARTIFACT=""
SBOM_FILE=""
RELEASE_JSON=""
VERIFY_MODE=false
KEY_ID="${KEY_ID:-}"
PUBLIC_KEYS_DIR="$REPO_ROOT/repos/keys"
TIMESTAMP_SERVER="${TIMESTAMP_SERVER:-https://freetsa.org/tsr}"

# --- Argument parsing ---
while [ $# -gt 0 ]; do
  case "$1" in
    --artifact)       ARTIFACT="$2";       shift 2 ;;
    --sbom)           SBOM_FILE="$2";      shift 2 ;;
    --release-json)   RELEASE_JSON="$2";   shift 2 ;;
    --verify)         VERIFY_MODE=true; ARTIFACT="$2"; shift 2 ;;
    --key-id)         KEY_ID="$2";         shift 2 ;;
    --public-keys-dir) PUBLIC_KEYS_DIR="$2"; shift 2 ;;
    --help) grep '^#' "$0" | grep -v '#!/' | sed 's/^# \{0,2\}//'; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

# --- Verify required tools ---
_require_tool() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "ERROR: Required tool not found: $1" >&2
    echo "  Install instructions: $2" >&2
    exit 1
  fi
}

# TODO: Uncomment when tools are installed in build environment
# _require_tool cosign "https://docs.sigstore.dev/cosign/installation/"
# _require_tool minisign "https://jedisct1.github.io/minisign/"

# --- Verify mode ---
if [ "$VERIFY_MODE" = true ]; then
  echo "[verify] Verifying signatures for: $ARTIFACT"

  for ext in iso qcow2 raw ova; do
    f="${ARTIFACT}.${ext}"
    sig="${f}.sig"
    if [ -f "$f" ] && [ -f "$sig" ]; then
      echo "  Verifying $f..."
      # TODO: cosign verify-blob --key "$PUBLIC_KEYS_DIR/image-signing.pub" --signature "$sig" "$f"
      echo "  [stub] cosign verify-blob $f"
    fi
  done

  if [ -f "${ARTIFACT}.sbom.spdx.json" ]; then
    echo "  Verifying SBOM attestation..."
    # TODO: cosign verify-attestation --type spdxjson --key "$PUBLIC_KEYS_DIR/image-signing.pub" "$f"
    echo "  [stub] cosign verify-attestation"
  fi

  echo "[verify] Verification complete (stub — no actual verification performed)"
  exit 0
fi

# --- Signing mode ---

# Validate signing key is available
if [ -z "${COSIGN_KEY:-}" ]; then
  echo "WARNING: COSIGN_KEY environment variable not set" >&2
  echo "         Set COSIGN_KEY to a key file path or KMS URI (e.g., gcpkms://...)" >&2
  echo "         Signing will be skipped in this stub." >&2
fi

# Sign image artifacts
for ext in iso qcow2 raw ova; do
  f="${ARTIFACT}.${ext}"
  if [ -f "$f" ]; then
    echo "[sign] Signing $f..."
    # TODO: cosign sign-blob --key "$COSIGN_KEY" --output-signature "${f}.sig" "$f"
    echo "  [stub] cosign sign-blob $f → ${f}.sig"

    # Compute and record checksum
    # TODO: sha256sum "$f" > "${f}.sha256"
    echo "  [stub] sha256sum $f → ${f}.sha256"
  fi
done

# Attach SBOM as cosign attestation
if [ -n "$SBOM_FILE" ] && [ -f "$SBOM_FILE" ]; then
  echo "[sign] Attaching SBOM attestation: $SBOM_FILE"
  # TODO: cosign attest --predicate "$SBOM_FILE" --type spdxjson --key "$COSIGN_KEY" "$IMAGE_REF"
  echo "  [stub] cosign attest $SBOM_FILE"
fi

# Sign release.json with minisign
if [ -n "$RELEASE_JSON" ] && [ -f "$RELEASE_JSON" ]; then
  echo "[sign] Signing release metadata: $RELEASE_JSON"
  if [ -z "${MINISIGN_KEY:-}" ]; then
    echo "  WARNING: MINISIGN_KEY not set, skipping release.json signing" >&2
  else
    # TODO: minisign -S -s "$MINISIGN_KEY" -m "$RELEASE_JSON" -x "${RELEASE_JSON}.minisig"
    echo "  [stub] minisign -S $RELEASE_JSON → ${RELEASE_JSON}.minisig"
  fi
fi

echo ""
echo "Signing complete (stub — no actual signing performed)"
echo "NOTE: Set COSIGN_KEY and MINISIGN_KEY environment variables for real signing."

#!/bin/sh
# validate-manifest.sh — PulsarOS manifest validator
#
# Validates a YAML manifest against the appropriate JSON Schema and
# applies profile-level constraint checks.
#
# Usage:
#   validate-manifest.sh <manifest.yaml>
#   validate-manifest.sh --all            Validate all manifests in profiles/
#   validate-manifest.sh --role <role.yaml>
#
# Exit codes:
#   0  Validation passed
#   1  Validation failed (errors printed to stderr)
#   2  Tool dependency missing

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SCHEMAS_DIR="$REPO_ROOT/sdk/schemas"

# --- Argument parsing ---
MANIFEST=""
VALIDATE_ALL=false
ROLE_MODE=false

case "${1:-}" in
  --all)  VALIDATE_ALL=true ;;
  --role) ROLE_MODE=true; MANIFEST="${2:-}" ;;
  --help)
    grep '^#' "$0" | grep -v '#!/' | sed 's/^# \{0,2\}//'
    exit 0
    ;;
  "")
    echo "Usage: validate-manifest.sh <manifest.yaml> | --all | --role <role.yaml>" >&2
    exit 1
    ;;
  *)  MANIFEST="$1" ;;
esac

# --- Tool availability check ---
_check_tools() {
  local missing=0

  # Check for Python 3 (used as fallback YAML+JSON Schema validator)
  if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: python3 is required for manifest validation" >&2
    missing=1
  fi

  # Check for jsonschema Python package
  if ! python3 -c "import jsonschema" 2>/dev/null; then
    echo "ERROR: Python 'jsonschema' package is required" >&2
    echo "  Install: pip3 install jsonschema pyyaml" >&2
    missing=1
  fi

  # Check for PyYAML
  if ! python3 -c "import yaml" 2>/dev/null; then
    echo "ERROR: Python 'pyyaml' package is required" >&2
    echo "  Install: pip3 install pyyaml" >&2
    missing=1
  fi

  if [ "$missing" -ne 0 ]; then
    exit 2
  fi
}

# --- Core validation function ---
_validate_file() {
  local manifest="$1"
  local schema_file="$2"
  local label="$3"

  if [ ! -f "$manifest" ]; then
    echo "ERROR: File not found: $manifest" >&2
    return 1
  fi

  echo "Validating: $label"

  # Step 1: YAML syntax check
  python3 -c "
import sys, yaml
try:
    with open('$manifest') as f:
        yaml.safe_load(f)
    print('  [OK] YAML syntax')
except yaml.YAMLError as e:
    print(f'  [FAIL] YAML syntax: {e}', file=sys.stderr)
    sys.exit(1)
"

  # Step 2: JSON Schema validation
  python3 - <<PYEOF
import sys, yaml, json
from jsonschema import validate, ValidationError, SchemaError

with open('$manifest') as f:
    doc = yaml.safe_load(f)

with open('$schema_file') as f:
    schema = json.load(f)

try:
    validate(instance=doc, schema=schema)
    print('  [OK] JSON Schema validation')
except ValidationError as e:
    print(f'  [FAIL] Schema violation: {e.message}', file=sys.stderr)
    print(f'         Path: {list(e.absolute_path)}', file=sys.stderr)
    sys.exit(1)
except SchemaError as e:
    print(f'  [FAIL] Schema file error: {e.message}', file=sys.stderr)
    sys.exit(1)
PYEOF

  # Step 3: Profile constraint checks (for image manifests)
  if [ "$schema_file" = "$SCHEMAS_DIR/image-manifest.schema.json" ]; then
    python3 - <<PYEOF
import sys, yaml, json

with open('$manifest') as f:
    manifest = yaml.safe_load(f)

# TODO: Load profile schema and apply constraint checks:
#   - arch in profile.allowed_arches
#   - channel in profile.allowed_channels
#   - filesystem.mode matches profile.filesystem_mode (if not overrideable)
#   - kernel.family in profile.kernel_families
#   - features all in profile.features_available
#   - packages.include not in profile.base_packages.forbidden
#   - packages.exclude not in profile.base_packages.required
#   - services.disable not in profile.base_services.always_enabled

profile = manifest.get('profile', '')
arch = manifest.get('arch', '')
channel = manifest.get('channel', '')

# Minimal inline constraint check until profile manifests are machine-readable
IMMUTABLE_PROFILES = {'edge', 'node'}
MUTABLE_PROFILES = {'server', 'studio'}

fs_mode = manifest.get('filesystem', {}).get('mode', '')

if profile in IMMUTABLE_PROFILES and fs_mode != 'immutable':
    print(f'  [FAIL] Profile "{profile}" requires filesystem.mode: immutable (got: {fs_mode})', file=sys.stderr)
    sys.exit(1)

if profile in MUTABLE_PROFILES and fs_mode == 'immutable':
    print(f'  [WARN] Profile "{profile}" is mutable by default but manifest sets immutable', file=sys.stderr)

print('  [OK] Profile constraint checks')
PYEOF
  fi

  echo "  PASSED: $manifest"
}

# --- Validate all manifests ---
if [ "$VALIDATE_ALL" = true ]; then
  _check_tools
  errors=0

  echo "Validating all image manifests in profiles/..."
  for f in "$REPO_ROOT/profiles"/*/manifest.yaml; do
    if [ -f "$f" ]; then
      if ! _validate_file "$f" "$SCHEMAS_DIR/image-manifest.schema.json" "$(basename "$(dirname "$f")")/manifest.yaml"; then
        errors=$((errors + 1))
      fi
    fi
  done

  echo ""
  echo "Validating all role manifests in profiles/roles/..."
  for f in "$REPO_ROOT/profiles/roles"/*.yaml; do
    if [ -f "$f" ]; then
      if ! _validate_file "$f" "$SCHEMAS_DIR/role-manifest.schema.json" "roles/$(basename "$f")"; then
        errors=$((errors + 1))
      fi
    fi
  done

  echo ""
  if [ "$errors" -eq 0 ]; then
    echo "All manifests valid."
  else
    echo "FAILED: $errors manifest(s) failed validation." >&2
    exit 1
  fi
  exit 0
fi

# --- Validate single file ---
_check_tools

if [ "$ROLE_MODE" = true ]; then
  _validate_file "$MANIFEST" "$SCHEMAS_DIR/role-manifest.schema.json" "$MANIFEST"
else
  _validate_file "$MANIFEST" "$SCHEMAS_DIR/image-manifest.schema.json" "$MANIFEST"
fi

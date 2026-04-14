# Contributing to PulsarOS

Thank you for contributing to PulsarOS.

## Repo Overview

Before contributing, read [docs/architecture/repo-skeleton-v1.md](docs/architecture/repo-skeleton-v1.md) for the full annotated directory structure and ownership model.

## Contribution Areas

| Area | Directory | Notes |
|------|-----------|-------|
| Edition profiles | `profiles/` | YAML manifests, must validate against schema |
| Hardware overlays | `hardware/` | Per-platform kernel/firmware config |
| PulsarOS packages | `packages/` | CLI, update agent, installer, firstboot |
| Build system | `build/` | Scripts and pipeline definitions |
| Tests | `tests/` | Required for all changes to profiles and packages |
| Documentation | `docs/` | ADRs, specs, architecture docs |
| Labs/PoC | `labs/` | Experimental only, not merged to production |

## Manifest Changes

All image and profile manifests must:

1. Pass schema validation: `./build/scripts/validate-manifest.sh <file>`
2. Include a `channel` field set to `dev` for new work
3. Be reviewed against the appropriate ADR in [docs/adr/](docs/adr/)

## Adding a New ADR

Copy the template from `docs/adr/ADR-PACK-v2.md` and add a new ADR entry with:

- Sequential number (ADR-NNN)
- Status: `proposed | accepted | deprecated | superseded`
- Context, decision, consequences

## Security

Do **not** commit private signing keys. See [docs/security/security-baseline-spec.md](docs/security/security-baseline-spec.md) for the key management model.

Report security issues privately before filing a public issue.

## Code Style

- Shell scripts: POSIX-compatible where possible, `set -euo pipefail` at top
- YAML: 2-space indent, no tabs
- JSON Schema: `$schema` field required, `title` and `description` on all properties

## Branch Model

```
main        ← stable, protected
dev         ← integration branch
feature/*   ← feature branches (branch from dev)
fix/*       ← bug fix branches
```

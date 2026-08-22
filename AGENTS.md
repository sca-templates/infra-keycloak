# Keycloak — Service Guide

Self-hosted OIDC/JWT identity provider (single realm `sca`, authentication
only). Follow the sibling patterns exactly (`consul/`, `kafka/`, `vault/`) —
this repo is a copy-paste evolution of them.

## Ecosystem documentation (sca-docs)

The ecosystem docs live in the
[sca-docs](https://github.com/sca-templates/sca-docs) repository — the
single source of truth for ecosystem topology and conventions. Consult it
before writing or editing anything about topology, ports, networks, or
conventions. Principle: **one fact, one place** — depth lives in this repo,
topology/maps in the vault, pointers in READMEs.

- [04-infrastructure/INDEX.md](https://github.com/sca-templates/sca-docs/blob/main/04-infrastructure/INDEX.md) — infrastructure catalog
- [00-ecosystem/conventions.md](https://github.com/sca-templates/sca-docs/blob/main/00-ecosystem/conventions.md) — naming, links, catalogs
- [00-ecosystem/HOME.md](https://github.com/sca-templates/sca-docs/blob/main/00-ecosystem/HOME.md) — vault entry point
- [README.md](https://github.com/sca-templates/sca-docs/blob/main/README.md) — ecosystem vision + repository map
- [03-connections-map/connection-map.md](https://github.com/sca-templates/sca-docs/blob/main/03-connections-map/connection-map.md) — ecosystem graph
- [99-glossary/INDEX.md](https://github.com/sca-templates/sca-docs/blob/main/99-glossary/INDEX.md) — ubiquitous language
- [CONTRIBUTING.md](https://github.com/sca-templates/sca-docs/blob/main/CONTRIBUTING.md) — vault conventions and definition of done

Fetch them via the web, the GitHub API/MCP, or the raw URLs
(`https://raw.githubusercontent.com/sca-templates/sca-docs/main/<path>`).
Do not rely on a local checkout of `sca-docs`.

Keep the vault in sync: if a change materially alters this component (realm
design, ports, clients), update the corresponding vault note and open a PR in
`sca-docs` — or flag it in this repo's PR.

## Project

Single Keycloak server (`quay.io/keycloak/keycloak:26.0`) with its own private
Postgres: issuer on <http://127.0.0.1:8180/realms/sca>, management health on
`127.0.0.1:9008` — loopback only.

- **Authentication only**: login, MFA/TOTP, email verification; short-lived
  access tokens (5 min) validated by public signature at the edge by Kong.
  Authorization is never decided here.
- **One realm (`sca`), realm roles only** (`employee`, `customer`) — no
  groups, no per-account-type realms.
- **One client per application** (`sca-web`, `sca-mobile`); refresh-token
  rotation with zero reuse.
- **Audit events enabled**; the first-party listener plugin
  (`keycloak-events-listener`, planned repo) will forward them to go-authz.
- Realm imported from the declarative export `realm/sca-realm-export.json`.
  Production configuration source of truth lives in `infra-kubernetes`.

Full spec: the canonical note in the sca-docs vault
([infrastructure catalog](https://github.com/sca-templates/sca-docs/blob/main/04-infrastructure/INDEX.md)).

## Layout

- `compose.yml` — the stack: `keycloak` + `keycloak-postgres` (bridge
  network, healthchecks, only Keycloak publishes loopback ports).
- `realm/sca-realm-export.json` — declarative realm: realm roles, clients,
  event types. Single source of truth for local import.
- `Makefile` — targets: `help setup vault-secrets env up validate all down
  stop restart logs ps clean` (idempotent).
- `scripts/` — `vault-secrets.sh`, `gen-env.sh`, `validate.sh`.
- `.env.example` — non-secret vars, ports and secret placeholders; `.env` is
  generated from Vault, gitignored.
- `.github/` — CI (`validate.yml`), PR template, CONTRIBUTING, dependabot.
- `.mcp.json` + `.claude/` — Claude Code + codegraph MCP wiring.
- `.claude/skills/` — shared AI skills (`keycloak-lifecycle`, `sca-docs`);
  registered for opencode via `opencode.jsonc` (`skills.paths`).
- `opencode.jsonc` + `.opencode/` — opencode project config, MCP and `/up`,
  `/down`, `/ps`, `/validate` commands.
- `docs/` — conceptual docs (architecture); operational content and
  troubleshooting live in `README.md`.
- `0.Project_info/` — user tooling (commit/merge/prompt flows); do not touch.

## Commands

- `make help` — all targets.
- `make setup` — `vault-secrets` + `env`.
- `make all` — `setup` + `up` + `validate`.
- `make up` — compose up the stack.
- `make validate` — containers healthy, health endpoints ready, realm `sca`
  served through OIDC discovery.
- `make down stop restart logs ps clean` — stack lifecycle.
- CI mirrors the static checks in `.github/workflows/validate.yml`.

## Conventions

- `realm/sca-realm-export.json` is the **single source of truth** for local
  realm shape: change roles/clients/events there, never by hand in the admin
  console. Production overrides belong to `infra-kubernetes`.
- Only Keycloak publishes ports, bound to `127.0.0.1`; Postgres stays inside
  the bridge network with no published port.
- Shell scripts: `set -euo pipefail` + a header comment only; no other comments.
- `.env` is gitignored and generated by `scripts/gen-env.sh` from Vault
  `secret/keycloak/dev` (`KC_BOOTSTRAP_ADMIN_PASSWORD`,
  `KC_DB_PASSWORD`), `chmod 600`. AppRole role_id/secret_id land in
  `.secrets/` (gitignored). Never commit `.env` or `.secrets/`.
- `scripts/vault-secrets.sh` bootstraps the `keycloak` AppRole via
  `vault/scripts/add-service.sh keycloak "" --read-policy secret/data/keycloak/*`,
  saves the creds to `.secrets/`, and writes generated passwords to
  `secret/keycloak/dev` (`FORCE=1` rotates them).
- Content in English; changes land through a PR.

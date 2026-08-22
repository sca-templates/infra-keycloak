# keycloak — Self-hosted OIDC/JWT identity provider (authentication only)

Single-realm [Keycloak](https://www.keycloak.org/) deployment: login, MFA/TOTP
and token issuance for the whole platform — **authentication only**;
authorization stays in first-party services. Issuer on
`http://127.0.0.1:8180/realms/sca`, management health on `127.0.0.1:9008`
(**loopback only**). Image `quay.io/keycloak/keycloak:26.0`, backed by its own
private Postgres, realm imported from a declarative export.

| Service | Image | Local (development) | Production |
| --- | --- | --- | --- |
| Keycloak | `quay.io/keycloak/keycloak:26.0` | `8180` issuer+console, `9008` health | Same image behind Kong; admin console internal only |
| Postgres (keycloak) | `postgres:16-alpine` | internal to the stack (no published port) | Managed/HA per environment |

Integrates with the sibling projects:

- **infra-kong** ([infra-kong](https://github.com/sca-templates/infra-kong)) — validates access tokens at the edge against this realm's JWKS; unauthenticated requests never reach a service.
- **infra-vault** ([infra-vault](https://github.com/sca-templates/infra-vault)) — source of the admin bootstrap and DB passwords (`secret/keycloak/dev`, read via the `keycloak` AppRole).
- **infra-kubernetes** ([infra-kubernetes](https://github.com/sca-templates/infra-kubernetes)) — production realm/client configuration source of truth (declarative exports).
- **go-authz / keycloak-events-listener** (planned) — the events listener plugin forwards user/admin audit events over internal HTTP; this export already enables the event types it will consume.

## Quick Start (local)

```bash
# 1. Vault running and unsealed (once)
cd vault && make up && make unseal

# 2. All-in-one: Vault secrets + .env + up + validate
cd keycloak && make all

# 3. Verify
make validate
```

On subsequent starts `make up && make validate` is enough (`make all` is
idempotent too).

## Commands

| Command | Description |
| --- | --- |
| `make setup` | First time: Vault AppRole + passwords + `.env` (idempotent) |
| `make all` | `setup` + `up` + `validate` |
| `make up` | Starts Keycloak + its Postgres |
| `make validate` | Checks containers, health endpoints and realm import |
| `make vault-secrets` | Registers the `keycloak` AppRole + stores admin/DB passwords in Vault |
| `make env` | Generates `.env` from Vault |
| `make down` / `make restart` / `make stop` / `make logs` / `make ps` | Stack management |
| `make clean` | `down -v` + removes `.env` |

## Realm design (sca)

`realm/sca-realm-export.json` is mounted read-only into the container and
imported on first start (`--import-realm`). Design rules:

- **One realm** (`sca`) for the whole platform — one person may hold several
  account types, so account types are **realm roles** (`employee`,
  `customer`), never separate realms or groups.
- **One client per application**: `sca-web`, `sca-mobile` (public clients,
  standard flow only, no direct access grants).
- **Short-lived tokens**: access tokens live 5 minutes and are never extended
  at the edge — renewal goes through refresh tokens (rotation enabled, zero
  reuse).
- **Audit events enabled** (`LOGIN`, `LOGOUT`, `UPDATE_PASSWORD`, …): the
  first-party listener plugin (repo `keycloak-events-listener`) registers
  itself when deployed and forwards them asynchronously to go-authz.

Client/session policy changes are made in the export file — the realm is
declarative, like everything else in the ecosystem.

## How the secrets flow (local)

1. `scripts/vault-secrets.sh` registers the `keycloak` AppRole in Vault (via
   `vault/scripts/add-service.sh`, read-only policy on
   `secret/data/keycloak/*`) and saves the role_id/secret_id to `.secrets/`
   (gitignored).
2. It generates the admin password and DB password (`openssl rand -hex 16`)
   and stores them in `secret/keycloak/dev` (`FORCE=1` rotates them).
3. `scripts/gen-env.sh` (`make env`) reads them via the AppRole and writes
   `.env` (gitignored, `chmod 600`). Compose passes them through
   `env_file: .env`.

In production the same values come from AWS Secrets Manager via Ansible.

## Networking

- Bridge network inside the stack; only Keycloak publishes ports, bound to
  **loopback only** (`127.0.0.1:8180`, `127.0.0.1:9008`). Nothing is exposed
  on the LAN.
- The database is reachable only as `keycloak-postgres:5432` within the stack.
- In production Keycloak sits behind [infra-kong](https://github.com/sca-templates/infra-kong)
  at `https://<host>/auth`; the admin console stays internal.

## Usage examples

```bash
# OIDC discovery (public, no auth) — proves the realm is live
curl -s http://127.0.0.1:8180/realms/sca/.well-known/openid-configuration | python3 -m json.tool

# JWKS — the keys infra-kong validates tokens against
curl -s http://127.0.0.1:8180/realms/sca/protocol/openid-connect/certs

# Health (management interface)
curl -s http://127.0.0.1:9008/health/ready
```

## Troubleshooting

| Symptom | Probable cause | Fix |
| --- | --- | --- |
| `make env` / `make vault-secrets` fail | Vault is not running/unsealed | `cd vault && make up && make unseal` |
| Container restarts with DB errors | Postgres still starting | Wait for the healthcheck `start_period` (90s); check `make logs` |
| Discovery returns 404 for `/realms/sca` | Realm not imported yet | Import runs once on empty DB; `docker compose down -v && make all` to re-import |
| Admin password unknown | Generated and stored in Vault | `make env` then check `.env` locally |
| Console unreachable after host change | Port taken by another process | Change `KEYCLOAK_PORT` in `.env.example`/`.env` |

## Structure

```text
├── compose.yml                           # keycloak + private postgres (bridge net)
├── realm/sca-realm-export.json           # declarative realm: roles, clients, events
├── Makefile                              # orchestrator
├── .env.example                          # non-secret vars, ports, secret placeholders
├── scripts/
│   ├── vault-secrets.sh                  # AppRole + admin/DB passwords in Vault
│   ├── gen-env.sh                        # .env from Vault
│   └── validate.sh                       # containers, health, realm import
├── docs/                                 # architecture, index
└── .claude/skills/ + .opencode/          # agent skills and commands
```

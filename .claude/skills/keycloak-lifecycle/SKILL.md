---
name: keycloak-lifecycle
description: Start, stop and troubleshoot the Keycloak identity stack. Use when the user asks to make up/down/stop/restart, check realm import, health endpoints or OIDC discovery, or fix an unhealthy Keycloak/Postgres container.
---

# Keycloak lifecycle

- `make up` — start Keycloak + its private Postgres
- `make all` — `setup` + `up` + `validate`
- `make validate` — containers, health endpoints, realm import
- `make down` — stop and remove containers
- `make stop` / `make restart` — stop without removing / down + up
- `make ps` — container status
- `make logs` — follow logs
- `make clean` — `down -v` + remove `.env`

## Health checks

- `curl http://127.0.0.1:9008/health/ready` — management readiness
- `curl http://127.0.0.1:8180/realms/sca/.well-known/openid-configuration` — realm live
- `curl http://127.0.0.1:8180/realms/sca/protocol/openid-connect/certs` — JWKS for Kong
- `make ps` — both containers must be `healthy`

## Troubleshooting

- Restart loop with DB errors: Postgres is still starting — wait out the 90s
  `start_period`, then check `make logs`.
- Discovery 404 for `/realms/sca`: the import only runs on an empty database —
  `make down && make clean && make all` to re-import (dev data is disposable).
- Unknown admin password: it lives in Vault — `make env` regenerates `.env`.
- `make env` fails: Vault not running/unsealed — `cd ../vault && make up &&
  make unseal`; missing AppRole creds — run `make vault-secrets` first.

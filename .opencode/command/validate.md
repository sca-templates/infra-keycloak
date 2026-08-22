---
description: Run the full Keycloak validation suite (containers, health, realm import).
agent: build
---

# Validate

Run `make validate` from the repo root and report the result.
`validate.sh` checks container health, the management readiness endpoint and
OIDC discovery for the `sca` realm. If a check fails, isolate it with the
individual curls in the `keycloak-lifecycle` skill and fix it, then re-run.

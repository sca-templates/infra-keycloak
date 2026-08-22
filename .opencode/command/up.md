---
description: Start the Keycloak stack (compose up) and confirm the realm is served.
agent: build
---

# Up

Run `make up` from the repo root and confirm the realm is live
(`curl http://127.0.0.1:8180/realms/sca/.well-known/openid-configuration`).
The first start waits out a 90s healthcheck `start_period`.

#!/usr/bin/env bash
# gen-env.sh — Generates .env from Vault via the keycloak AppRole (local).
#   Reads secret/keycloak/dev (admin + DB passwords) and writes .env.
# Usage: make env
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VAULT_DIR="${VAULT_DIR:-$PROJECT_DIR/../vault}"
SECRETS_DIR="$VAULT_DIR/data/secrets"
SECRET_LOCAL_DIR="$PROJECT_DIR/.secrets"
OUT="$PROJECT_DIR/.env"
VAULT_ENV="${VAULT_ENV:-dev}"

VAULT_ADDR="$(grep -m1 '^VAULT_ADDR=' "$VAULT_DIR/.env" 2>/dev/null | cut -d= -f2- | tr -d '\n\r')"
VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8201}"
export VAULT_SKIP_VERIFY=true

if ! curl -sk -m 5 -o /dev/null "$VAULT_ADDR/v1/sys/health"; then
  echo "ERROR: Vault is not reachable at $VAULT_ADDR. Start it with: cd ../vault && make up && make unseal"
  exit 1
fi

ROLE_ID="$(cat "$SECRET_LOCAL_DIR/approle-keycloak-roleid.txt" 2>/dev/null || \
  cat "$SECRETS_DIR/approle-keycloak-roleid.txt" 2>/dev/null || true)"
SECRET_ID="$(cat "$SECRET_LOCAL_DIR/approle-keycloak-secretid.txt" 2>/dev/null || \
  cat "$SECRETS_DIR/approle-keycloak-secretid.txt" 2>/dev/null || true)"
if [ -z "$ROLE_ID" ] || [ -z "$SECRET_ID" ]; then
  echo "ERROR: AppRole credentials missing. Run first: make vault-secrets"
  exit 1
fi

LOGIN_JSON="$(curl -sk -X POST -H "Content-Type: application/json" \
  -d "{\"role_id\":\"$ROLE_ID\",\"secret_id\":\"$SECRET_ID\"}" \
  "$VAULT_ADDR/v1/auth/approle/login")"
VAULT_TOKEN="$(echo "$LOGIN_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin)["auth"]["client_token"])' 2>/dev/null || true)"
if [ -z "$VAULT_TOKEN" ]; then
  echo "ERROR: AppRole login failed. Re-run: make vault-secrets"
  exit 1
fi

echo "=== Reading secrets from Vault (AppRole: keycloak) ==="
SECRET_JSON="$(curl -sk -H "X-Vault-Token: $VAULT_TOKEN" "$VAULT_ADDR/v1/secret/data/keycloak/$VAULT_ENV")"
KC_BOOTSTRAP_ADMIN_PASSWORD="$(echo "$SECRET_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin)["data"]["data"]["KC_BOOTSTRAP_ADMIN_PASSWORD"])')"
KC_DB_PASSWORD="$(echo "$SECRET_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin)["data"]["data"]["KC_DB_PASSWORD"])')"

if [ -z "$KC_BOOTSTRAP_ADMIN_PASSWORD" ] || [ -z "$KC_DB_PASSWORD" ]; then
  echo "ERROR: Secrets are empty. Run first: make vault-secrets"
  exit 1
fi

cat > "$OUT" <<EOF
ENVIRONMENT=${VAULT_ENV:-local}

# Keycloak admin bootstrap
KC_BOOTSTRAP_ADMIN_USERNAME=kcadmin
KC_BOOTSTRAP_ADMIN_PASSWORD=${KC_BOOTSTRAP_ADMIN_PASSWORD}

# Keycloak database (private to this stack)
KC_DB_PASSWORD=${KC_DB_PASSWORD}

# Ports published on loopback
KEYCLOAK_PORT=8180
KEYCLOAK_MGMT_PORT=9008
EOF

chmod 0600 "$OUT"
echo ".env generated from Vault ($VAULT_ENV). Source: secret/keycloak/$VAULT_ENV (AppRole: keycloak)"

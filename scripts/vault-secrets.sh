#!/usr/bin/env bash
# vault-secrets.sh — Bootstraps Keycloak secrets in Vault (idempotent).
#   1. Registers the "keycloak" AppRole with a read-only policy on
#      secret/data/keycloak/*
#   2. Saves the AppRole role_id/secret_id into .secrets/ (gitignored)
#   3. Generates the admin password and DB password, storing them in
#      secret/keycloak/dev
# Usage: make vault-secrets   (FORCE=1 to rotate/overwrite)
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VAULT_DIR="${VAULT_DIR:-$PROJECT_DIR/../vault}"
SECRETS_DIR="$VAULT_DIR/data/secrets"
SECRET_LOCAL_DIR="$PROJECT_DIR/.secrets"

VAULT_ADDR="$(grep -m1 '^VAULT_ADDR=' "$VAULT_DIR/.env" 2>/dev/null | cut -d= -f2- | tr -d '\n\r')"
VAULT_ADDR="${VAULT_ADDR:-https://127.0.0.1:8201}"
VAULT_ENV="${VAULT_ENV:-dev}"
export VAULT_SKIP_VERIFY=true

VAULT_TOKEN="$(cat "$SECRETS_DIR/root-token.txt" 2>/dev/null || \
  docker exec prod-vault-1 cat /vault/data/secrets/root-token.txt 2>/dev/null | tr -d '\n\r' || true)"
if [ -z "$VAULT_TOKEN" ]; then
  echo "ERROR: Could not obtain the Vault token. Is it running? (cd ../vault && make up && make unseal)"
  exit 1
fi

if ! curl -sk -m 5 -o /dev/null "$VAULT_ADDR/v1/sys/health"; then
  echo "ERROR: Vault is not reachable at $VAULT_ADDR. Start it with: cd ../vault && make up && make unseal"
  exit 1
fi

vault_get() { curl -sk -H "X-Vault-Token: $VAULT_TOKEN" "$VAULT_ADDR/v1/$1"; }
vault_post() { curl -sk -H "X-Vault-Token: $VAULT_TOKEN" -H "Content-Type: application/json" -X POST "$VAULT_ADDR/v1/$1" -d "$2"; }

echo "=== 1. AppRole 'keycloak' ==="
ROLE_CODE="$(curl -sk -o /dev/null -w '%{http_code}' -H "X-Vault-Token: $VAULT_TOKEN" "$VAULT_ADDR/v1/auth/approle/role/keycloak")"
if [ "$ROLE_CODE" = "404" ]; then
  echo "Registering keycloak service in Vault..."
  if [ -x "$VAULT_DIR/scripts/add-service.sh" ]; then
    bash "$VAULT_DIR/scripts/add-service.sh" keycloak "" --read-policy "secret/data/keycloak/*"
  else
    echo "ERROR: $VAULT_DIR/scripts/add-service.sh not found"
    exit 1
  fi
else
  echo "AppRole keycloak already exists. (FORCE=1 to recreate it)"
fi

mkdir -p "$SECRET_LOCAL_DIR"
cp "$SECRETS_DIR/approle-keycloak-roleid.txt" "$SECRET_LOCAL_DIR/approle-keycloak-roleid.txt"
cp "$SECRETS_DIR/approle-keycloak-secretid.txt" "$SECRET_LOCAL_DIR/approle-keycloak-secretid.txt"
chmod 0600 "$SECRET_LOCAL_DIR/approle-keycloak-roleid.txt" "$SECRET_LOCAL_DIR/approle-keycloak-secretid.txt"
echo "AppRole credentials saved to $SECRET_LOCAL_DIR/ (gitignored)"

echo ""
echo "=== 2. Admin and DB passwords in secret/keycloak/$VAULT_ENV ==="
EXISTING="$(vault_get "secret/data/keycloak/$VAULT_ENV")"

if echo "$EXISTING" | grep -q '"KC_BOOTSTRAP_ADMIN_PASSWORD"' && [ "${FORCE:-0}" != "1" ]; then
  echo "Secrets already exist. (FORCE=1 to regenerate/rotate)"
  exit 0
fi

echo "Generating admin and DB passwords (openssl rand)..."
KC_BOOTSTRAP_ADMIN_PASSWORD="$(openssl rand -hex 16)"
KC_DB_PASSWORD="$(openssl rand -hex 16)"
if [ -z "$KC_BOOTSTRAP_ADMIN_PASSWORD" ] || [ -z "$KC_DB_PASSWORD" ]; then
  echo "ERROR: Could not generate passwords (openssl rand failed)"
  exit 1
fi

echo "Writing secrets to secret/keycloak/$VAULT_ENV..."
PAYLOAD=$(python3 - "$KC_BOOTSTRAP_ADMIN_PASSWORD" "$KC_DB_PASSWORD" <<'PY'
import json, sys
payload = {"data": {
  "KC_BOOTSTRAP_ADMIN_PASSWORD": sys.argv[1],
  "KC_DB_PASSWORD": sys.argv[2],
}}
print(json.dumps(payload))
PY
)
vault_post "secret/data/keycloak/$VAULT_ENV" "$PAYLOAD"

echo ""
echo "=== Secrets written to secret/keycloak/$VAULT_ENV ==="
vault_get "secret/data/keycloak/$VAULT_ENV" | python3 -c "import sys,json; d=json.load(sys.stdin)['data']['data']; print('\n'.join(f'  {k}=***' for k in d))"
echo ""
echo "Next step: make env"

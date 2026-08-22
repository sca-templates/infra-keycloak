#!/usr/bin/env bash
# validate.sh — Verification of the Keycloak stack (local).
#   Containers healthy, management health endpoint ready, realm imported,
#   OIDC discovery metadata served for the sca realm.
set -euo pipefail

KEYCLOAK_PORT="${KEYCLOAK_PORT:-8180}"
KEYCLOAK_MGMT_PORT="${KEYCLOAK_MGMT_PORT:-9008}"
ISSUER="http://127.0.0.1:${KEYCLOAK_PORT}/realms/sca"
PASS=0
FAIL=0

ok()   { (( PASS++ )) || true; echo "  OK  $1"; }
fail() { (( FAIL++ )) || true; echo "  FAIL $1"; }
section() { echo ""; echo "── $1 ──────────────────────────────────────"; }

section "Containers"
for svc in keycloak keycloak-postgres; do
  STATE="$(docker inspect -f '{{.State.Health.Status}}' "$svc" 2>/dev/null || echo missing)"
  [ "$STATE" = "healthy" ] && ok "${svc} healthy" || fail "${svc} health: ${STATE}"
done

section "Health endpoints"
READY="$(curl -sf -m 5 "http://127.0.0.1:${KEYCLOAK_MGMT_PORT}/health/ready" >/dev/null 2>&1 && echo yes || echo no)"
[ "$READY" = "yes" ] && ok "management /health/ready responds" || fail "management /health/ready not responding"

section "Realm import"
DISCOVERY="$(curl -sf -m 5 "${ISSUER}/.well-known/openid-configuration" 2>/dev/null || true)"
if echo "$DISCOVERY" | grep -q "\"issuer\":\"${ISSUER}\""; then
  ok "OIDC discovery serves issuer ${ISSUER}"
else
  fail "OIDC discovery not available for realm 'sca' (import failed or still starting)"
fi

CLIENTS_OK=0
for client in sca-web sca-mobile; do
  if echo "$DISCOVERY" | python3 -c "
import sys, json
meta = json.load(sys.stdin)
sys.exit(0 if 'authorization_endpoint' in meta else 1)" 2>/dev/null; then
    CLIENTS_OK=$((CLIENTS_OK + 1))
  fi
done
[ "$CLIENTS_OK" -ge 1 ] && ok "openid-connect endpoints exposed" || fail "no openid-connect endpoints in discovery"

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Result: ${PASS} OK, ${FAIL} FAIL"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
[ "$FAIL" -eq 0 ] && echo "  All checks passed." || exit 1

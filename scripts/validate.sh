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
  if [ "$STATE" = "healthy" ]; then
    ok "${svc} healthy"
  else
    fail "${svc} health: ${STATE}"
  fi
done

section "Health endpoints"
READY="$(curl -sf -m 5 "http://127.0.0.1:${KEYCLOAK_MGMT_PORT}/health/ready" >/dev/null 2>&1 && echo yes || echo no)"
if [ "$READY" = "yes" ]; then
  ok "management /health/ready responds"
else
  fail "management /health/ready not responding"
fi

section "Realm import"
DISCOVERY="$(curl -sf -m 5 "${ISSUER}/.well-known/openid-configuration" 2>/dev/null || true)"
if echo "$DISCOVERY" | grep -q "\"issuer\":\"${ISSUER}\""; then
  ok "OIDC discovery serves issuer ${ISSUER}"
else
  fail "OIDC discovery not available for realm 'sca' (import failed or still starting)"
fi

if echo "$DISCOVERY" | grep -q '"authorization_endpoint"'; then
  ok "openid-connect endpoints exposed"
else
  fail "no openid-connect endpoints in discovery"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Result: ${PASS} OK, ${FAIL} FAIL"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
[ "$FAIL" -eq 0 ] && echo "  All checks passed." || exit 1

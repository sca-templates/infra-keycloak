SHELL := /bin/bash
.ONESHELL:
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

COMPOSE_FILE := compose.yml
COMPOSE_PROJECT_NAME := keycloak
COMPOSE := docker compose -f $(COMPOSE_FILE) -p $(COMPOSE_PROJECT_NAME)
# Vault is a sibling project in this repo (aws/vault)
VAULT_DIR := $(shell dirname $(abspath $(lastword $(MAKEFILE_LIST))))/../vault

.PHONY: help
help:
	@echo 'keycloak — Self-hosted OIDC/JWT identity provider (authentication only)'
	@echo ''
	@echo '  make setup         First time: Vault secrets + .env (idempotent)'
	@echo '  make all           setup + up + validate (all-in-one)'
	@echo '  make up            Start Keycloak + its Postgres'
	@echo '  make validate      Verify health, realm import and issuer metadata'
	@echo ''
	@echo '  make vault-secrets Store admin/DB secrets in Vault'
	@echo '  make env           Generate .env from Vault'
	@echo ''
	@echo '  make down          Stop and remove stack'
	@echo '  make restart       down + up'
	@echo '  make stop          Stop without removing'
	@echo '  make logs          Live logs'
	@echo '  make ps            Container status'
	@echo '  make clean         down + remove .env and volumes'

.PHONY: vault-secrets
vault-secrets:
	@echo '=== Storing Keycloak secrets in Vault ==='
	scripts/vault-secrets.sh

.PHONY: env
env:
	@echo '=== Generating .env from Vault ==='
	scripts/gen-env.sh

.PHONY: setup
setup: vault-secrets env
	@echo '=== Setup complete. Next: make up ==='

.PHONY: up
up:
	@echo '=== Starting Keycloak stack ==='
	$(COMPOSE) up -d

.PHONY: validate
validate:
	@echo '=== Validating Keycloak ==='
	scripts/validate.sh

.PHONY: all
all: setup up validate
	@echo ''
	@echo '============================================'
	@echo '  Keycloak ready:'
	@echo '  Issuer      : http://127.0.0.1:8180/realms/sca'
	@echo '  Admin CLI   : http://127.0.0.1:8180 (admin console — internal only)'
	@echo '  Health      : http://127.0.0.1:9008/health'
	@echo '============================================'

.PHONY: down
down:
	@echo '=== Stopping stack ==='
	$(COMPOSE) down

.PHONY: restart
restart: down up

.PHONY: stop
stop:
	$(COMPOSE) stop

.PHONY: logs
logs:
	$(COMPOSE) logs -f

.PHONY: ps
ps:
	$(COMPOSE) ps

.PHONY: clean
clean:
	@echo '=== Cleaning up ==='
	-$(COMPOSE) down -v 2>/dev/null || true
	rm -f .env
	@echo 'Done.'

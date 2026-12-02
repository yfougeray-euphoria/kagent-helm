#!/usr/bin/env bash
# Crée rôles, logins et schéma kagent dans Cloud SQL (à lancer une fois, rejouable).
# Usage :
#   export ADMIN_CONNECTION_STRING='postgresql://postgres:...@HOST:5432/kagent?sslmode=require'
#   export KAGENT_OWNER_PASSWORD=... KAGENT_READWRITE_PASSWORD=...
#   ./db-setup.sh
# Requiert psql >= 15 (\getenv).
set -euo pipefail
: "${ADMIN_CONNECTION_STRING:?}" "${KAGENT_OWNER_PASSWORD:?}" "${KAGENT_READWRITE_PASSWORD:?}"

psql "$ADMIN_CONNECTION_STRING" --no-psqlrc --set=ON_ERROR_STOP=1 --single-transaction \
  --set=kagent_schema=kagent \
  --set=kagent_owner_role=kagent_owner \
  --set=kagent_owner_user=kagent_owner_user \
  --set=kagent_readwrite_role=kagent_readwrite \
  --set=kagent_readwrite_user=kagent_readwrite_user \
  --command='\getenv kagent_owner_password KAGENT_OWNER_PASSWORD' \
  --command='\getenv kagent_readwrite_password KAGENT_READWRITE_PASSWORD' \
  --file="$(dirname "$0")/setup.sql"

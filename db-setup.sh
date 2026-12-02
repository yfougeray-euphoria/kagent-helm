#!/usr/bin/env bash
# Crée la base, les rôles, les logins et le schéma kagent dans Cloud SQL (rejouable).
# Usage :
#   export ADMIN_CONNECTION_STRING='postgresql://postgres:...@HOST:5432/?sslmode=require'   # SANS nom de base
#   export KAGENT_OWNER_PASSWORD=... KAGENT_READWRITE_PASSWORD=...
#   ./db-setup.sh
# Mots de passe passés en --set (compatible psql < 15) : visibles dans ps le temps du script.
set -euo pipefail
: "${ADMIN_CONNECTION_STRING:?}" "${KAGENT_OWNER_PASSWORD:?}" "${KAGENT_READWRITE_PASSWORD:?}"
DB=kagent

# 1. Créer la base si absente (CREATE DATABASE interdit en transaction, donc appel séparé sur "postgres")
PGDATABASE=postgres psql "$ADMIN_CONNECTION_STRING" --no-psqlrc --set=ON_ERROR_STOP=1 <<SQL
SELECT 'CREATE DATABASE $DB' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = '$DB')\gexec
SQL

# 2. Rôles, logins, schéma (dans la base kagent)
PGDATABASE=$DB psql "$ADMIN_CONNECTION_STRING" --no-psqlrc --set=ON_ERROR_STOP=1 --single-transaction \
  --set=kagent_schema=kagent \
  --set=kagent_owner_role=kagent_owner \
  --set=kagent_owner_user=kagent_owner_user \
  --set=kagent_readwrite_role=kagent_readwrite \
  --set=kagent_readwrite_user=kagent_readwrite_user \
  --set=kagent_owner_password="$KAGENT_OWNER_PASSWORD" \
  --set=kagent_readwrite_password="$KAGENT_READWRITE_PASSWORD" \
  --file="$(dirname "$0")/setup.sql"

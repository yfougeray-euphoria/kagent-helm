#!/usr/bin/env bash
# Crée la base, les rôles, les logins et le schéma kagent dans Cloud SQL (rejouable).
# Usage :
#   export ADMIN_CONNECTION_STRING='postgresql://postgres:...@HOST:5432/?sslmode=require'   # SANS nom de base
#   export KAGENT_OWNER_PASSWORD=... KAGENT_READWRITE_PASSWORD=...
#   ./db-setup.sh
set -euo pipefail
: "${ADMIN_CONNECTION_STRING:?}" "${KAGENT_OWNER_PASSWORD:?}" "${KAGENT_READWRITE_PASSWORD:?}"
DB=kagent

# Mots de passe limités à [A-Za-z0-9._-] : rien à échapper ni dans \set ni dans les URLs des Secrets
for p in "$KAGENT_OWNER_PASSWORD" "$KAGENT_READWRITE_PASSWORD"; do
  [[ "$p" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "Mot de passe invalide : utiliser openssl rand -hex 24"; exit 1; }
done

# 1. Créer la base si absente (CREATE DATABASE interdit en transaction, donc appel séparé sur "postgres")
PGDATABASE=postgres psql "$ADMIN_CONNECTION_STRING" --no-psqlrc --set=ON_ERROR_STOP=1 <<SQL
SELECT 'CREATE DATABASE $DB' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = '$DB')\gexec
SQL

# 2. Rôles, logins, schéma (dans la base kagent)
# Mots de passe passés par stdin (\set) : hors de la liste des processus, compatible psql < 15
{
  printf '\\set kagent_owner_password %s\n' "$KAGENT_OWNER_PASSWORD"
  printf '\\set kagent_readwrite_password %s\n' "$KAGENT_READWRITE_PASSWORD"
  cat "$(dirname "$0")/setup.sql"
} | PGDATABASE=$DB psql "$ADMIN_CONNECTION_STRING" --no-psqlrc --set=ON_ERROR_STOP=1 --single-transaction \
  --set=kagent_schema=kagent \
  --set=kagent_owner_role=kagent_owner \
  --set=kagent_owner_user=kagent_owner_user \
  --set=kagent_readwrite_role=kagent_readwrite \
  --set=kagent_readwrite_user=kagent_readwrite_user \
  --file=-

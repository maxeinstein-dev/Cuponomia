#!/bin/bash
# Roda uma unica vez, quando o volume do Postgres e criado (docker-entrypoint-initdb.d).
# Cria um usuario e um banco por servico, para cada servico continuar dono dos seus dados
# mesmo dividindo a mesma instancia do Postgres.
set -euo pipefail

: "${MANAGEMENT_DB_PASSWORD:?MANAGEMENT_DB_PASSWORD nao definida}"
: "${VALIDATION_DB_PASSWORD:?VALIDATION_DB_PASSWORD nao definida}"

psql -v ON_ERROR_STOP=1 \
    --username "$POSTGRES_USER" \
    --dbname "$POSTGRES_DB" \
    -v management_password="$MANAGEMENT_DB_PASSWORD" \
    -v validation_password="$VALIDATION_DB_PASSWORD" <<'EOSQL'
CREATE ROLE coupon_management LOGIN PASSWORD :'management_password';
CREATE DATABASE coupon_management OWNER coupon_management;
REVOKE ALL ON DATABASE coupon_management FROM PUBLIC;

CREATE ROLE coupon_validation LOGIN PASSWORD :'validation_password';
CREATE DATABASE coupon_validation OWNER coupon_validation;
REVOKE ALL ON DATABASE coupon_validation FROM PUBLIC;
EOSQL

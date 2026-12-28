#!/bin/sh
# Runs the rule tests on a throwaway local Postgres database. Pass psql connection options as arguments.
set -e
cd "$(dirname "$0")"
psql "$@" -q -d postgres -c 'drop database if exists togetherwhere_test' -c 'create database togetherwhere_test'
psql "$@" -q -v ON_ERROR_STOP=1 -d togetherwhere_test -f local_auth_stub.sql
for f in ../migrations/*.sql; do psql "$@" -q -v ON_ERROR_STOP=1 -d togetherwhere_test -f "$f"; done
for t in *_test.sql; do
  psql "$@" -q -v ON_ERROR_STOP=1 -d togetherwhere_test -f "$t" 2>&1 >/dev/null | sed 's/^psql:[^ ]* //'
done

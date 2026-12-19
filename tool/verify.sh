#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

dart format --output=none --set-exit-if-changed packages examples

for pkg in packages/jaspr_next_middleware packages/jaspr_next_env packages/jaspr_next packages/jaspr_next_cli packages/jaspr_next_orm examples/blog examples/orm_basic; do
  echo "==> $pkg"
  (cd "$pkg" && dart pub get && dart analyze && dart test)
done

echo "All package checks passed."

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
dart run slang
dart run build_runner build --delete-conflicting-outputs "$@"
# The generators don't lay their output out like the rest of the code. Without
# this the check for committed generated files fails on layout alone.
find lib \( -name '*.g.dart' -o -name '*.freezed.dart' \) -print0 | xargs -0 dart format > /dev/null

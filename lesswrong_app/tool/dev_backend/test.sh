#!/usr/bin/env bash
# Does everything the app can do on the site, on a site of your own:
#
#     tool/dev_backend/test.sh ~/ForumMagnum
set -euo pipefail
cd "$(dirname "$0")/../.."
tool/dev_backend/with_backend.sh "${1:?Which ForumMagnum checkout?}" \
  flutter test --run-skipped -t backend \
  --dart-define=LW_BASE_URL=http://localhost:3456 "${@:2}"

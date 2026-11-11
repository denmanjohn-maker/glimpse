#!/usr/bin/env bash
# Print the app version from App/project.yml.
# With an argument (e.g. v0.2.0 or 0.2.0), also verify it matches the tag.
set -euo pipefail
cd "$(dirname "$0")/.."

app=$(sed -n 's/.*MARKETING_VERSION: "\(.*\)".*/\1/p' App/project.yml)
echo "MARKETING_VERSION = $app"
[ -n "$app" ] || { echo "error: no MARKETING_VERSION in App/project.yml" >&2; exit 1; }

if [ $# -gt 0 ]; then
  want=${1#v}
  echo "tag               = $want"
  [ "$app" = "$want" ] || { echo "error: tag does not match MARKETING_VERSION" >&2; exit 1; }
fi

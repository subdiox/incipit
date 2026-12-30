#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
if ! command -v xcodegen >/dev/null 2>&1; then
    HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
fi

# Xcode Cloud supplies the team of the configured product.
export INCIPIT_DEVELOPMENT_TEAM="$CI_TEAM_ID"
exec ./scripts/duo project

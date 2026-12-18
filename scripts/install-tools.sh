#!/usr/bin/env bash
# One-time setup for developers. Installs xcbeautify, which scripts/build.sh requires.
# Safe to rerun: it does nothing when xcbeautify is already installed.
set -euo pipefail

if ! command -v brew >/dev/null 2>&1; then
  echo "Homebrew is required to install tools. Install it from https://brew.sh and rerun this script." >&2
  exit 1
fi

if command -v xcbeautify >/dev/null 2>&1; then
  echo "xcbeautify already installed: $(xcbeautify --version)"
else
  brew install xcbeautify
  echo "xcbeautify installed: $(xcbeautify --version)"
fi

# SwiftLint powers the opt-in pre-commit hook (scripts/install-hooks.sh).
if command -v swiftlint >/dev/null 2>&1; then
  echo "swiftlint already installed: $(swiftlint --version)"
else
  brew install swiftlint
  echo "swiftlint installed: $(swiftlint --version)"
fi

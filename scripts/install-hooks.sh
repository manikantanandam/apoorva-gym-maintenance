#!/usr/bin/env bash
# Opt-in: points git at the versioned hooks in .githooks/ (pre-commit runs SwiftLint).
# Safe to rerun. Undo with: git config --unset core.hooksPath
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

chmod +x .githooks/pre-commit
git config core.hooksPath .githooks
echo "Git hooks installed (core.hooksPath=.githooks)."
echo "Uninstall: git config --unset core.hooksPath"

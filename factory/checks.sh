#!/usr/bin/env bash
# Factory quality gate: verify factory scripts and configuration are valid.
# Runs from the main checkout with the job's worktree as working directory.
set -euo pipefail

echo "=== Factory checks ==="

# Verify required tools
for tool in jq bash git; do
  if ! command -v "$tool" &> /dev/null; then
    echo "ERROR: $tool not found" >&2
    exit 1
  fi
done

# Verify bash syntax in factory scripts
for script in factory/bin/job factory/bin/gate factory/bin/route factory/checks.sh; do
  if [[ -f "$script" ]]; then
    if ! bash -n "$script" 2>/dev/null; then
      echo "ERROR: Syntax error in $script" >&2
      exit 1
    fi
  fi
done

# Verify JSON config is valid
if ! jq empty factory/config.json 2>/dev/null; then
  echo "ERROR: Invalid JSON in factory/config.json" >&2
  exit 1
fi

# Verify protected paths
protected_paths=$(jq -r '.protected_paths[]' factory/config.json 2>/dev/null || echo "")
if [[ -n "$protected_paths" ]]; then
  for path in $protected_paths; do
    if git diff origin/master --name-only | grep -q "^$path$"; then
      echo "ERROR: Protected path $path was modified" >&2
      exit 1
    fi
  done
fi

echo "✓ All checks passed"
exit 0
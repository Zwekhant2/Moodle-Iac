#!/usr/bin/env bash
set -euo pipefail
cfn-lint -r eu-north-1 -t */main.yaml
bash demo/build.sh --check
python scripts/check.py
for script in scripts/*.sh; do bash -n "$script"; done
python scripts/drill.py

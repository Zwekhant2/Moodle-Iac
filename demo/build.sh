#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash -n bootstrap.sh
render() {
    cat header.txt
    sed 's/^/          /' bootstrap.sh
    cat <<'YAML'
Outputs:
  Site:
    Value: !Sub 'https://${Server.PublicIp}/'
  Node:
    Value: !Ref Server
YAML
}
case "${1:-}" in
    --check) render | diff -u demo.yaml - ;;
    "") render >demo.yaml ;;
    *) echo "Usage: bash demo/build.sh [--check]" >&2; exit 2 ;;
esac
cfn-lint -r eu-north-1 -t demo.yaml

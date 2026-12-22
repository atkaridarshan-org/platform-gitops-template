#!/usr/bin/env bash
# Checks everything Argo CD would read: plain manifests against their schemas, and every service's
# values against the exact chart release it pins. Needs git, helm, kubectl, kubeconform and yq.
set -euo pipefail
shopt -s nullglob # there may be no services yet
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
check() { kubeconform -strict -ignore-missing-schemas -kubernetes-version 1.36.0 -summary "$@"; }

if git grep -nE '__[A-Z][A-Z_]*__'; then
  echo "The values above are not filled in. Run scripts/configure.sh" >&2
  exit 1
fi

echo "Manifests"
# every YAML file except Helm values, the settings of services and the dashboards
files=$(git ls-files clusters platform apps | grep '\.yaml$' | grep -vE 'values\.yaml$|^clusters/[^/]+/values/|/config\.yaml$|^platform/monitoring/dashboards/')
# shellcheck disable=SC2086 # one argument per file, and no name has spaces
check $files

kubectl kustomize platform/monitoring/dashboards | check -

for config in apps/*/*/*/config.yaml; do
  dir=$(dirname "$config")
  release=$(yq -r .chartRelease "$config")
  if [[ ! -d "$work/$release" ]]; then
    git clone -q --depth 1 --branch "$release" https://github.com/atkaridarshan-org/helm-charts.git "$work/$release" 2>/dev/null \
      || { echo "$config: chart release '$release' does not exist" >&2; exit 1; }
  fi
  echo "$dir ($release)"
  helm template "$(basename "$dir")" "$work/$release/charts/service" -f "$dir/values.yaml" | check -
done

#!/usr/bin/env bash
# Writes the values from settings.env into every file that needs them. Run it once, right after creating
# the repo from the template. Needs git and perl.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -f settings.env ]] || { echo "Copy settings.example.env to settings.env and fill it in first" >&2; exit 1; }
set -a
# shellcheck source=settings.example.env
source settings.env
set +a

status=0
need() {
  [[ "${!1:-}" =~ ^$2$ ]] || { echo "settings.env: $1 is missing or not valid: '${!1:-}'" >&2; status=1; }
}
need GITHUB_ORG '[A-Za-z0-9-]+'
need GITOPS_REPO '[A-Za-z0-9._-]+'
need SEPARATE_PROD 'true|false'
need_cluster() {
  local account=$1_AWS_ACCOUNT_ID region=$1_AWS_REGION
  need "$account" '[0-9]{12}'
  need "$region" '[a-z]+(-[a-z]+)+-[0-9]'
  need "$1_PLATFORM_NAME" '[a-z][a-z0-9-]*'
  need "$1_DOMAIN" '[a-z0-9-]+(\.[a-z0-9-]+)+'
  need "$1_VPC_ID" 'vpc-[0-9a-f]+'
  need "$1_CERTIFICATE_ARN" "arn:aws:acm:${!region:-}:${!account:-}:certificate/[0-9a-f-]+"
}
need_cluster NONPROD
if [[ ${SEPARATE_PROD:-} == true ]]; then
  need_cluster PROD
  for name in PLATFORM_NAME DOMAIN; do
    nonprod=NONPROD_$name prod=PROD_$name
    [[ "${!nonprod:-}" != "${!prod:-}" ]] || { echo "settings.env: $nonprod and $prod must differ" >&2; status=1; }
  done
fi
[[ $status == 0 ]] || exit 1

export KARGO_SYNCS_PROD=false BACKSTAGE_ENV=production,separate-prod
if [[ $SEPARATE_PROD == false ]]; then
  KARGO_SYNCS_PROD=true BACKSTAGE_ENV=production
  for name in AWS_ACCOUNT_ID AWS_REGION PLATFORM_NAME DOMAIN; do
    nonprod=NONPROD_$name
    export "PROD_$name=${!nonprod}"
  done
  # The one cluster also gets what only prod has
  if [[ -d clusters/prod ]]; then
    git mv clusters/prod/bootstrap/services-prod.yaml clusters/nonprod/bootstrap/
    git mv clusters/prod/namespaces/* clusters/nonprod/namespaces/
    git rm -rq clusters/prod
    find clusters/prod -type d -empty -delete # Git leaves the emptied folders
  fi
  if [[ -d optional/backstage/clusters/prod ]]; then
    git rm -rq optional/backstage/clusters/nonprod
    git mv optional/backstage/clusters/prod optional/backstage/clusters/nonprod
  fi
fi
export REGISTRY=$PROD_AWS_ACCOUNT_ID.dkr.ecr.$PROD_AWS_REGION.amazonaws.com/$PROD_PLATFORM_NAME

files=$(git grep -lE '__[A-Z][A-Z_]*__') || { echo "Nothing left to fill in"; exit 0; }
# Only names set above are replaced; validate.sh reports any other
# shellcheck disable=SC2016 # Perl reads $ENV, not the shell
xargs perl -pi -e 's/__([A-Z][A-Z_]*)__/exists $ENV{$1} ? $ENV{$1} : $&/ge' <<<"$files"
echo "Filled in $(wc -l <<<"$files" | tr -d ' ') files. Look at the result with: git diff"

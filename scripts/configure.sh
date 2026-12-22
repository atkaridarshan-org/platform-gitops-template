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
need AWS_ACCOUNT_ID '[0-9]{12}'
need AWS_REGION '[a-z]+(-[a-z]+)+-[0-9]'
need PLATFORM_NAME '[a-z][a-z0-9-]*'
need DOMAIN '[a-z0-9-]+(\.[a-z0-9-]+)+'
need VPC_ID 'vpc-[0-9a-f]+'
need CERTIFICATE_ARN "arn:aws:acm:${AWS_REGION:-}:${AWS_ACCOUNT_ID:-}:certificate/[0-9a-f-]+"
[[ $status == 0 ]] || exit 1

files=$(git grep -lE '__[A-Z][A-Z_]*__') || { echo "Nothing left to fill in"; exit 0; }
# Only names from settings.env are replaced; validate.sh reports any other
# shellcheck disable=SC2016 # Perl reads $ENV, not the shell
xargs perl -pi -e 's/__([A-Z][A-Z_]*)__/exists $ENV{$1} ? $ENV{$1} : $&/ge' <<<"$files"
echo "Filled in $(wc -l <<<"$files" | tr -d ' ') files. Look at the result with: git diff"

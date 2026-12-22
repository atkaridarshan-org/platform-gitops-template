#!/usr/bin/env bash
# Checks the template itself: no real values in it, and the result is valid once it is filled in,
# with one cluster or two, with and without the optional parts. Needs what scripts/validate.sh needs, and perl.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "No real values"
# account numbers (not part of a longer hash), VPC IDs, certificates, access keys, email addresses, and platform addresses that skip the domain token
real='(^|[^0-9a-f])[0-9]{12}([^0-9a-f]|$)|vpc-[0-9a-f]{8}|certificate/[0-9a-f]{8}|AKIA[0-9A-Z]{16}|[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]{2}|[a-z0-9]\.dkr\.ecr\.|(argocd|kargo|grafana|backstage|bookstore(-[a-z]+)?)\.[a-z0-9-]+\.[a-z]'
allowed='111122223333|444455556666|vpc-0123456789abcdef0|(kargo\.akuity|argocd\.argoproj|grafana\.github)\.io'
if git grep -nIE "$real" -- . ':!tests/template.sh' | grep -vE "$allowed"; then
  echo "The lines above look like real values. Use a token from settings.example.env" >&2
  exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git ls-files -z | xargs -0 tar -c | tar -x -C "$work"
cd "$work"
git init -q
git add -A
git -c user.name=test -c user.email= commit -qm template

for separate in true false; do
  git reset -q --hard
  git clean -qfd
  sed "s/^SEPARATE_PROD=.*/SEPARATE_PROD=$separate/" settings.example.env >settings.env
  scripts/configure.sh
  echo "Separate prod: $separate, without the optional parts"
  scripts/validate.sh
  echo "Separate prod: $separate, with the optional parts"
  cp -R optional/*/. .
  git add -A
  scripts/validate.sh
done

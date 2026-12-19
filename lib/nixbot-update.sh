#!/usr/bin/env bash
set -euo pipefail

name=$1
repo=$2
branch=update/$name

export NIX_CONFIG="experimental-features = nix-command flakes"
export UPDATE_SANDBOX=require

git config --global user.name "github-actions[bot]"
git config --global user.email "41898282+github-actions[bot]@users.noreply.github.com"

git clone --quiet "https://github.com/$repo.git" work
cd work
current_version=$(nix eval --raw ".#packages.x86_64-linux.$name.version")
if git fetch --quiet origin "$branch"; then
  echo "Reusing existing branch $branch"
  git checkout -q -B "$branch" "origin/$branch"
  if ! git rebase -q origin/main; then
    echo "Rebase of $branch onto main failed, discarding stale branch"
    git rebase --abort
    git reset -q --hard origin/main
  fi
else
  git checkout -q -B "$branch" origin/main
fi

app_token() {
  APP_CLIENT_ID=$(jq -r .app.data.clientId "$HERCULES_CI_SECRETS_JSON") \
    APP_PRIVATE_KEY=$(jq -r .app.data.privateKey "$HERCULES_CI_SECRETS_JSON") \
    python3 "$CI_SCRIPTS/app_token.py" "$repo" "$@"
}

export GITHUB_OUTPUT=$PWD/../update-outputs
: >"$GITHUB_OUTPUT"
# Read-only token for API rate limits.
GITHUB_TOKEN=$(app_token contents=read)
# The effect holds the App key from its start, unlike the workflow's update step.
env -u NIXBOT_API_TOKEN -u NIXBOT_ID_TOKEN_REQUEST_TOKEN GITHUB_TOKEN="$GITHUB_TOKEN" \
  bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /run --tmpfs /tmp \
  --bind "$PWD" "$PWD" --ro-bind "$PWD/.git" "$PWD/.git" --bind "$GITHUB_OUTPUT" "$GITHUB_OUTPUT" \
  --dir /tmp/home --setenv HOME /tmp/home --setenv TMPDIR /tmp \
  --unshare-pid --die-with-parent \
  -- python3 "$CI_SCRIPTS/update.py" package "$name"

output() {
  sed -n "s/^$1=//p" "$GITHUB_OUTPUT"
}

if [[ $(output updated) != true ]]; then
  exit 0
fi

# Minted only now, so that a long update cannot outlast the token's hour.
GH_TOKEN=$(app_token contents=write pull_requests=write) \
  GITHUB_REPOSITORY=$repo \
  PR_LABELS=dependencies,automated \
  AUTO_MERGE=true \
  CHANGELOG_URL=$(output changelog) \
  python3 "$CI_SCRIPTS/create_pr.py" package "$name" "$current_version" "$(output new_version)"

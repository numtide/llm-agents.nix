#!/usr/bin/env bash
# nixbot-update all REPO: update every line "TYPE NAME" of $UPDATE_ITEMS, $UPDATE_JOBS at a time.
set -euo pipefail

export NIX_CONFIG="experimental-features = nix-command flakes"
export UPDATE_SANDBOX=require

mode=$1
repo=$2

if [[ $mode == all ]]; then
  git config --global user.name "github-actions[bot]"
  git config --global user.email "41898282+github-actions[bot]@users.noreply.github.com"
  # Each update starts from a local clone of this one.
  git clone --quiet "https://github.com/$repo.git" main
  : >failed
  xargs -P "$UPDATE_JOBS" -L 1 "$0" item "$repo" <"$UPDATE_ITEMS" || true
  if [[ -s failed ]]; then
    echo "Failed updates:"
    sort failed
    exit 1
  fi
  exit 0
fi

type=$3
name=$4

if [[ $mode == item ]]; then
  dir=$PWD/$type-$name
  mkdir "$dir"
  # One stuck updater must not hold its slot until nixbot kills the whole effect.
  if ! (cd "$dir" && timeout -k 1m 1h "$0" one "$repo" "$type" "$name") 2>&1 | sed -u "s|^|$name: |"; then
    echo "$type $name" >>failed
  fi
  rm -rf "$dir"
  exit 0
fi

git clone --quiet ../main work
cd work
git remote set-url origin "https://github.com/$repo.git"
case $type in
package)
  branch=update/$name
  current_version=$(nix eval --raw ".#legacyPackages.x86_64-linux.$name.version")
  ;;
flake-input)
  branch=update-$name
  current_version=$(jq -r --arg name "$name" '.nodes[$name].locked.rev // "unknown" | .[:8]' flake.lock)
  ;;
esac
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
  -- python3 "$CI_SCRIPTS/update.py" "$type" "$name"

output() {
  sed -n "s/^$1=//p" "$GITHUB_OUTPUT"
}

if [[ $(output updated) != true ]]; then
  exit 0
fi

# Minted only now, so that a long update cannot outlast the token's hour.
# RUNNER_TEMP: create_pr.py publishes from a clone there, one per update.
GH_TOKEN=$(app_token contents=write pull_requests=write) \
  GITHUB_REPOSITORY=$repo \
  RUNNER_TEMP=$(dirname "$PWD") \
  PR_LABELS=dependencies,automated \
  AUTO_MERGE=true \
  CHANGELOG_URL=$(output changelog) \
  python3 "$CI_SCRIPTS/create_pr.py" "$type" "$name" "$current_version" "$(output new_version)"

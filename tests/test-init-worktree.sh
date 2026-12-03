#!/usr/bin/env bash
set -euo pipefail

init="$(cd "$(dirname "$0")/.." && pwd)/bin/ai-gh-init"
fixture="$(mktemp -d)"
trap 'rm -rf "${fixture:?}"' EXIT
account_home="$fixture/home"
repo="$fixture/repo"
tree="$fixture/linked tree"
mkdir -p "$account_home/.config/ai-gh"
printf '%s\n' '#!/bin/sh' 'echo "Logged in to github.com account test-user"' > "$fixture/gh"
chmod +x "$fixture/gh"
printf '%s\n' "$fixture/gh" > "$account_home/.config/ai-gh/real-gh-path"
git init -q "$repo"
git -C "$repo" -c user.name=test -c user.email=test@example.org -c commit.gpgSign=false commit -qm seed --allow-empty
git -C "$repo" worktree add -q --detach "$tree"
mkdir "$tree/subdir"
cd "$tree/subdir"
initialize() { HOME="$account_home" "$init" test-user; }
expect_failure() {
  if initialize; then
    echo 'unexpected successful initialization' >&2
    exit 1
  fi
}
tag="$tree/.ai-gh-account"
initialize
grep -qxF test-user "$tag"
git -C "$tree" check-ignore -q .ai-gh-account
test ! -e "$repo/.ai-gh-account"

printf 'previous\n' > "$tag"
printf '!/.ai-gh-account\n' > "$tree/.gitignore"
expect_failure
grep -qxF previous "$tag"

git -C "$tree" add -f .ai-gh-account
expect_failure
grep -qxF previous "$tag"
git -C "$tree" rm -q --cached .ai-gh-account
: > "$tree/.gitignore"
ln -sf "$fixture/target" "$tag"
expect_failure
test -L "$tag"
test ! -e "$fixture/target"
echo 'init worktree checks passed'

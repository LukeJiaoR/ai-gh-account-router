#!/usr/bin/env bash
set -euo pipefail

router_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
root="$(mktemp -d)"
trap 'rm -rf "${root:?}"' EXIT
test_home="$root/home"
target="$test_home/.local/bin"
mkdir -p "$target" "$root/vendor"
printf '#!/bin/sh\nexit 0\n' > "$root/vendor/gh"
chmod +x "$root/vendor/gh"
run() {
  env HOME="$test_home" PATH="$root/vendor:$target:/usr/bin:/bin" AI_GH_INSTALL_SKILLS=none bash "$router_root/$1" > "$root/log" 2>&1
}

# Refuse a conflicting second destination before changing the first.
printf 'unrelated\n' > "$target/ai-gh-init"
if run install.sh; then exit 1; fi
[[ ! -e "$target/gh" && ! -e "$test_home/.config/ai-gh/real-gh-path" ]]
grep -Fxq 'unrelated' "$target/ai-gh-init"
rm "$target/ai-gh-init"

# Do not follow even a broken destination symlink.
ln -s "$root/missing" "$target/gh"
if run install.sh; then exit 1; fi
[[ -L "$target/gh" && ! -e "$root/missing" ]]
rm "$target/gh"

run install.sh
grep -Fq "PATH warning: gh resolves to $root/vendor/gh" "$root/log"
grep -Fxq "$root/vendor/gh" "$test_home/.config/ai-gh/real-gh-path"
run install.sh
cmp "$router_root/bin/gh" "$target/gh"
cmp "$router_root/bin/ai-gh-init" "$target/ai-gh-init"

printf 'replacement\n' > "$target/gh"
if run install.sh; then exit 1; fi
if run uninstall.sh; then exit 1; fi
grep -Fxq 'replacement' "$target/gh"
[[ ! -e "$target/ai-gh-init" && -e "$root/vendor/gh" ]]

rm "$target/gh"
run install.sh
run uninstall.sh
[[ ! -e "$target/gh" && ! -e "$target/ai-gh-init" && -e "$root/vendor/gh" ]]
echo 'installer ownership checks passed'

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
  env HOME="$test_home" PATH="$root/vendor:$target:/usr/bin:/bin" AI_GH_INSTALL_SKILLS="${2:-none}" bash "$router_root/$1" > "$root/log" 2>&1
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
# An unchanged installed skill remains upgradeable and removable.
generic="$test_home/.agent-skills/github-account-router/SKILL.md"
codex="$test_home/.codex/skills/github-account-router/SKILL.md"
claude="$test_home/.claude/skills/github-account-router/SKILL.md"
legacy="$test_home/.agent-skills/github-ai-account/SKILL.md"
mkdir -p "$(dirname "$claude")" "$(dirname "$legacy")"
printf 'manually installed\n' > "$claude"
printf 'legacy custom copy\n' > "$legacy"
run install.sh generic,codex,claude
run install.sh generic,codex,claude
cmp "$router_root/agent-instructions/SKILL.md" "$generic"
cmp "$router_root/agent-instructions/SKILL.md" "$codex"
grep -Fxq 'manually installed' "$claude"

# Neither reinstall nor removal may touch a locally edited or unowned skill.
printf 'custom local edits\n' > "$generic"
run install.sh generic,codex,claude
grep -Fq "Preserved: $generic" "$root/log"
grep -Fxq 'custom local edits' "$generic"
if run uninstall.sh; then exit 1; fi
grep -Fq "Preserved: $generic" "$root/log"
grep -Fq "Removed: $codex" "$root/log"
grep -Fxq 'custom local edits' "$generic"
grep -Fxq 'manually installed' "$claude"
grep -Fxq 'legacy custom copy' "$legacy"
[[ ! -e "$codex" && ! -e "$target/gh" && ! -e "$target/ai-gh-init" ]]

echo 'installer ownership checks passed'

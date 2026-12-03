#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/install.sh"
status=0
for name in gh ai-gh-init; do
  target="$HOME/.local/bin/$name"
  if [[ ! -e "$target" && ! -L "$target" ]]; then continue; fi
  if owns_binary "$name"; then
    rm "$target"
    rm -f "$receipt_dir/$name.sha256"
    echo "Removed: $target"
  else
    echo "Preserved: $target is unrecognized or modified." >&2
    status=1
  fi
done
skill_roots=("$HOME/.agent-skills" "$HOME/.codex/skills" "$HOME/.claude/skills" "$HOME/.agy/skills")

for root in "${skill_roots[@]}"; do
  rm -f "$root/github-account-router/SKILL.md"
  rm -f "$root/github-ai-account/SKILL.md"
  rmdir "$root/github-account-router" 2>/dev/null || true
  rmdir "$root/github-ai-account" 2>/dev/null || true
done

echo "Removed:"
for root in "${skill_roots[@]}"; do
  echo "  $root/github-account-router/SKILL.md"
  echo "  $root/github-ai-account/SKILL.md (legacy)"
done
echo
echo "Kept config:"
echo "  $HOME/.config/ai-gh/real-gh-path"
echo
echo "If needed, remove manually:"
echo "  rm -rf ~/.config/ai-gh"
echo
echo "Run:"
echo "  hash -r"
exit "$status"

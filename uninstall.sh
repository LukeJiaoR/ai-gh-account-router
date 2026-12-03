#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/install.sh"
status=0
for name in gh ai-gh-init; do
  target="$HOME/.local/bin/$name"
  if [[ ! -e "$target" && ! -L "$target" ]]; then continue; fi
  if owns_file "$target" "$receipt_dir/$name.sha256"; then
    rm "$target"
    rm -f "$receipt_dir/$name.sha256"
    echo "Removed: $target"
  else
    echo "Preserved: $target is unrecognized or modified." >&2
    status=1
  fi
done
for item in "${skill_candidates[@]}"; do
  IFS='|' read -r id label root <<< "$item"
  target_dir="$root/github-account-router"
  target="$target_dir/SKILL.md"
  receipt="$receipt_dir/skill-$id.sha256"
  legacy="$root/github-ai-account/SKILL.md"
  if [[ -L "$target_dir" || -e "$target" || -L "$target" ]]; then
    if [[ ! -L "$target_dir" ]] && owns_file "$target" "$receipt"; then
      rm "$target"
      rm -f "$receipt"
      rmdir "$target_dir" 2>/dev/null || true
      echo "Removed: $target"
    else
      echo "Preserved: $target is unrecognized or modified." >&2
      status=1
    fi
  fi
  if [[ -e "$legacy" || -L "$legacy" ]]; then
    echo "Preserved legacy skill: $legacy. Review it before removing it manually." >&2
  fi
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

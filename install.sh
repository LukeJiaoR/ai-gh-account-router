#!/usr/bin/env bash
set -euo pipefail

router_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
receipt_dir="$HOME/.config/ai-gh/installed"

binary_digest() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum < "$1" | awk '{print $1}'
  else
    shasum -a 256 < "$1" | awk '{print $1}'
  fi
}

owns_file() {
  local target="$1" receipt="$2" digest expected
  [ -f "$target" ] && [ ! -L "$target" ] || return 1
  [[ -f "$receipt" && ! -L "$receipt" ]] || return 1
  IFS= read -r expected < "$receipt" || return 1
  digest="$(binary_digest "$target")" || return 1
  [[ "$digest" == "$expected" ]]
}

skill_candidates=(
  "generic|Generic agent skills|$HOME/.agent-skills"
  "codex|Codex|$HOME/.codex/skills"
  "claude|Claude|$HOME/.claude/skills"
  "agy|AGY|$HOME/.agy/skills"
)

# Uninstall shares the ownership check and skill roots without installing anything.
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then return; fi

for name in gh ai-gh-init; do
  target="$HOME/.local/bin/$name"
  if [[ -e "$target" || -L "$target" ]] && ! owns_file "$target" "$receipt_dir/$name.sha256"; then
    echo "Install stopped: existing $target is unrecognized or modified. Move it aside to continue." >&2
    exit 1
  fi
done

mkdir -p "$HOME/.local/bin" "$HOME/.config/ai-gh"

find_real_gh() {
  if [ -f "$HOME/.config/ai-gh/real-gh-path" ]; then
    local saved
    saved="$(cat "$HOME/.config/ai-gh/real-gh-path")"

    if [[ -f "$saved" && -x "$saved" && ! "$saved" -ef "$HOME/.local/bin/gh" ]]; then
      printf "%s\n" "$saved"
      return 0
    fi
  fi

  local candidates
  candidates="$(
    {
      type -a -P gh 2>/dev/null || true
      printf "%s\n" /opt/homebrew/bin/gh /usr/local/bin/gh /usr/bin/gh
    } | awk '!seen[$0]++'
  )"

  while IFS= read -r candidate; do
    [ -z "$candidate" ] && continue

    case "$candidate" in
      "$HOME/.local/bin/gh")
        continue
        ;;
    esac

    if [[ -f "$candidate" && -x "$candidate" && ! "$candidate" -ef "$HOME/.local/bin/gh" ]]; then
      printf "%s\n" "$candidate"
      return 0
    fi
  done <<< "$candidates"

  return 1
}

skill_source="$router_root/agent-instructions/SKILL.md"
installed_skill_dirs=""
skipped_skill_dirs=""

skill_root_for_id() {
  local requested="$1"
  local item id label root

  for item in "${skill_candidates[@]}"; do
    IFS='|' read -r id label root <<< "$item"
    if [ "$id" = "$requested" ]; then
      printf "%s\n" "$root"
      return 0
    fi
  done

  return 1
}

skill_label_for_id() {
  local requested="$1"
  local item id label root

  for item in "${skill_candidates[@]}"; do
    IFS='|' read -r id label root <<< "$item"
    if [ "$id" = "$requested" ]; then
      printf "%s\n" "$label"
      return 0
    fi
  done

  return 1
}

append_installed_skill() {
  local path="$1"
  installed_skill_dirs="${installed_skill_dirs}
  ${path}"
}

install_skill_to_root() {
  local id="$1" root="$2"
  local target_dir="$root/github-account-router"
  local target="$target_dir/SKILL.md" receipt="$receipt_dir/skill-$id.sha256"
  local legacy="$root/github-ai-account/SKILL.md" digest

  if [[ -L "$target_dir" ]] || { [[ -e "$target" || -L "$target" ]] && ! owns_file "$target" "$receipt"; }; then
    echo "Preserved: $target is unrecognized or modified. Skill install skipped." >&2
    return 0
  fi

  mkdir -p "$target_dir"
  digest="$(binary_digest "$skill_source")"
  install -m 0644 "$skill_source" "$target"
  printf '%s\n' "$digest" > "$receipt"

  if [[ -e "$legacy" || -L "$legacy" ]]; then
    echo "Preserved legacy skill: $legacy. Review it before removing it manually." >&2
  fi

  append_installed_skill "$target"
}

install_skill_id() {
  local id="$1"
  local root

  root="$(skill_root_for_id "$id" || true)"
  if [ -z "$root" ]; then
    echo "Unknown agent id: $id" >&2
    return 2
  fi

  install_skill_to_root "$id" "$root"
}

install_existing_skill_roots() {
  local item id label root count=0

  for item in "${skill_candidates[@]}"; do
    IFS='|' read -r id label root <<< "$item"
    if [ -d "$root" ]; then
      install_skill_to_root "$id" "$root"
      count=$((count + 1))
    else
      skipped_skill_dirs="${skipped_skill_dirs}
  ${label}: $root"
    fi
  done

  return 0
}

install_all_skill_roots() {
  local item id label root

  for item in "${skill_candidates[@]}"; do
    IFS='|' read -r id label root <<< "$item"
    install_skill_to_root "$id" "$root"
  done
}

install_selected_skill_roots() {
  local selection="$1"
  local token

  selection="${selection//,/ }"

  for token in $selection; do
    case "$token" in
      generic|codex|claude|agy)
        install_skill_id "$token"
        ;;
      *)
        echo "Unknown skill target '$token'. Expected one of: generic,codex,claude,agy" >&2
        return 2
        ;;
    esac
  done
}

prompt_skill_install() {
  local existing_count=0
  local item id label root status default_choice choice numbers number selected_ids=""

  echo
  echo "Agent skill install"
  echo "-------------------"
  echo "The wrapper itself is installed automatically."
  echo "The portable SKILL.md can also be installed for local agents."
  echo "Missing agent directories are not created unless you explicitly choose them."
  echo
  echo "Known agent skill roots:"

  number=1
  for item in "${skill_candidates[@]}"; do
    IFS='|' read -r id label root <<< "$item"
    if [ -d "$root" ]; then
      status="exists"
      existing_count=$((existing_count + 1))
    else
      status="missing"
    fi
    printf "  %d) %-20s %-8s %s\n" "$number" "$label" "[$status]" "$root"
    number=$((number + 1))
  done

  echo
  echo "Choose skill install mode:"
  echo "  1) Install to existing agent roots only"
  echo "  2) Choose agents manually (creates selected missing roots)"
  echo "  3) Skip skill install"
  echo "  4) Install to all known roots (creates missing roots)"

  if [ "$existing_count" -gt 0 ]; then
    default_choice="1"
  else
    default_choice="3"
  fi

  read -r -p "Select [${default_choice}]: " choice
  choice="${choice:-$default_choice}"

  case "$choice" in
    1)
      install_existing_skill_roots
      ;;
    2)
      echo
      echo "Enter target numbers or ids, separated by spaces."
      echo "Examples: 1 2    or    codex claude agy"
      read -r -p "Targets: " numbers

      for token in $numbers; do
        case "$token" in
          1) selected_ids="$selected_ids generic" ;;
          2) selected_ids="$selected_ids codex" ;;
          3) selected_ids="$selected_ids claude" ;;
          4) selected_ids="$selected_ids agy" ;;
          generic|codex|claude|agy) selected_ids="$selected_ids $token" ;;
          *)
            echo "Unknown selection '$token'" >&2
            return 2
            ;;
        esac
      done

      if [ -z "${selected_ids// }" ]; then
        echo "No skill targets selected. Skipping skill install."
      else
        install_selected_skill_roots "$selected_ids"
      fi
      ;;
    3)
      echo "Skipping agent skill install."
      ;;
    4)
      install_all_skill_roots
      ;;
    *)
      echo "Invalid choice: $choice" >&2
      return 2
      ;;
  esac
}

configure_skill_install() {
  if [ ! -f "$skill_source" ]; then
    echo "Skill source not found: $skill_source. Skipping skill install." >&2
    return 0
  fi

  case "${AI_GH_INSTALL_SKILLS:-}" in
    none|skip|false|0)
      echo "Skipping agent skill install because AI_GH_INSTALL_SKILLS=${AI_GH_INSTALL_SKILLS}."
      return 0
      ;;
    existing)
      install_existing_skill_roots
      return 0
      ;;
    all)
      install_all_skill_roots
      return 0
      ;;
    generic|codex|claude|agy|*,*)
      install_selected_skill_roots "$AI_GH_INSTALL_SKILLS"
      return 0
      ;;
    "")
      ;;
    *)
      echo "Invalid AI_GH_INSTALL_SKILLS value: $AI_GH_INSTALL_SKILLS" >&2
      echo "Use: none, existing, all, or comma-separated ids: generic,codex,claude,agy" >&2
      return 2
      ;;
  esac

  if [ -t 0 ]; then
    prompt_skill_install
  else
    install_existing_skill_roots
  fi
}

real_gh="$(find_real_gh || true)"

if [ -z "$real_gh" ]; then
  echo "Cannot find real gh binary. Install GitHub CLI first." >&2
  exit 1
fi

printf "%s\n" "$real_gh" > "$HOME/.config/ai-gh/real-gh-path"

mkdir -p "$receipt_dir"
for name in gh ai-gh-init; do
  digest="$(binary_digest "$router_root/bin/$name")"
  install -m 0755 "$router_root/bin/$name" "$HOME/.local/bin/$name"
  printf '%s\n' "$digest" > "$receipt_dir/$name.sha256"
done

configure_skill_install

if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]] && ! grep -Fxq 'export PATH="$HOME/.local/bin:$PATH"' "$HOME/.zshrc" 2>/dev/null; then
  echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.zshrc"
  echo "Added ~/.local/bin to ~/.zshrc"
fi

echo
echo "Installed ai-gh-account-router."
echo "Real gh:  $real_gh"
echo "Wrapper:  $HOME/.local/bin/gh"
echo "Init:     $HOME/.local/bin/ai-gh-init"

resolved="$(command -v gh || true)"
if [[ ! "$resolved" -ef "$HOME/.local/bin/gh" ]]; then
  echo "PATH warning: gh resolves to ${resolved:-no executable} in this shell." >&2
  echo 'Put the wrapper first: export PATH="$HOME/.local/bin:$PATH"; hash -r' >&2
fi

if [ -n "$installed_skill_dirs" ]; then
  echo "Skills installed:${installed_skill_dirs}"
else
  echo "Skills:   none installed"
fi

if [ -n "$skipped_skill_dirs" ]; then
  echo "Missing skill roots skipped:${skipped_skill_dirs}"
fi

echo
echo "Run:"
echo '  source ~/.zshrc'
echo '  hash -r'
echo '  which gh'
echo '  type -a gh'
echo
echo "Per repo:"
echo '  cd /path/to/repo'
echo '  ai-gh-init'
echo '  gh ai-account'

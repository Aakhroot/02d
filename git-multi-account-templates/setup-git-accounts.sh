#!/usr/bin/env bash
set -euo pipefail

# Interactive and config-driven setup script for multiple isolated GitHub accounts.
# Creates per-account ~/.gitconfig-<label> files, adds includeIf rules to
# ~/.gitconfig, creates repo folders, optionally generates ed25519 SSH keys,
# tests SSH auth, and clones repos into the matching account folder.
#
# Usage:
#   ./setup-git-accounts.sh
#   ./setup-git-accounts.sh --config accounts.conf

GITCONFIG_PATH="$HOME/.gitconfig"
SSH_DIR="$HOME/.ssh"
CONFIG_FILE=""
TEST_ONLY=0
LAST_GH_USER=""

# Summary tracking arrays
declare -a SUMMARY_ACCOUNTS=()
declare -a SUMMARY_REPOS=()

usage() {
  cat <<EOF
Usage: $0 [--config <file>] [--test]

Options:
  --config <file>   Run non-interactively using a config file.
                    Format per line (lines starting with # are ignored):
                    label|git_name|git_email|repo_dir|key_path|repo1,repo2
                    (repo_dir, key_path, and repos are optional)
  --test            Test GitHub SSH connections for configured accounts and exit.
                    With --config, tests accounts listed in that file; otherwise
                    tests all ~/.gitconfig-* account configs.
  -h, --help        Show this help message.
EOF
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --config)
        [[ $# -ge 2 ]] || { echo "Error: --config requires a file path."; exit 1; }
        CONFIG_FILE="$2"
        shift 2
        ;;
      --test)
        TEST_ONLY=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        echo "Unknown option: $1"
        usage
        exit 1
        ;;
    esac
  done
}

expand_tilde() {
  local path="$1"
  echo "${path/#\~/$HOME}"
}

to_tilde_path() {
  local path="$1"
  echo "${path/#$HOME/\~}"
}

ensure_trailing_slash() {
  local path="$1"
  [[ "$path" == */ ]] && echo "$path" || echo "$path/"
}

copy_to_clipboard() {
  local file="$1"
  if command -v pbcopy >/dev/null 2>&1; then
    pbcopy < "$file" && echo "Copied public key to clipboard (pbcopy)."
  elif command -v wl-copy >/dev/null 2>&1; then
    wl-copy < "$file" && echo "Copied public key to clipboard (wl-copy)."
  elif command -v xclip >/dev/null 2>&1; then
    xclip -selection clipboard < "$file" && echo "Copied public key to clipboard (xclip)."
  elif command -v xsel >/dev/null 2>&1; then
    xsel --clipboard --input < "$file" && echo "Copied public key to clipboard (xsel)."
  elif command -v clip.exe >/dev/null 2>&1; then
    clip.exe < "$file" && echo "Copied public key to clipboard (clip.exe)."
  fi
}

backup_gitconfig() {
  if [[ -f "$GITCONFIG_PATH" && ! -f "${GITCONFIG_PATH}.bak" ]]; then
    cp "$GITCONFIG_PATH" "${GITCONFIG_PATH}.bak"
    echo "Backed up existing ~/.gitconfig to ~/.gitconfig.bak"
  fi
}

ensure_base_gitconfig() {
  if [[ ! -f "$GITCONFIG_PATH" ]]; then
    cat > "$GITCONFIG_PATH" <<'EOF'
# Multi-account Git configuration
# Managed by setup-git-accounts.sh

[user]
	useConfigOnly = true
EOF
    echo "Created $GITCONFIG_PATH"
    return
  fi

  if ! grep -qE '^\s*useConfigOnly\s*=\s*true' "$GITCONFIG_PATH"; then
    cat >> "$GITCONFIG_PATH" <<'EOF'

[user]
	useConfigOnly = true
EOF
  fi
}

write_account_config() {
  local account_cfg="$1"
  local label="$2"
  local git_name="$3"
  local git_email="$4"
  local key_tilde="$5"

  local desired
  desired="$(cat <<EOF
# Isolated Git config for account: ${label}

[user]
	name = ${git_name}
	email = ${git_email}

[core]
	sshCommand = ssh -i ${key_tilde} -o IdentitiesOnly=yes
EOF
)"

  if [[ -f "$account_cfg" ]] && [[ "$(cat "$account_cfg")" == "$desired" ]]; then
    echo "$account_cfg is already up to date."
  else
    printf '%s\n' "$desired" > "$account_cfg"
    echo "Updated $account_cfg"
  fi
}

test_ssh_auth() {
  local label="$1"
  local key_path="$2"

  LAST_GH_USER=""
  echo "Testing GitHub SSH auth for '$label'..."
  local output
  # GitHub returns exit code 1 even on successful SSH auth, so capture output safely.
  output="$(ssh -T -i "$key_path" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new git@github.com 2>&1 || true)"
  echo "  $output"
  if [[ "$output" == *"successfully authenticated"* ]]; then
    LAST_GH_USER="$(echo "$output" | sed -nE 's/.*Hi ([^!]+)!.*/\1/p')"
    return 0
  fi
  return 1
}

verify_cloned_repo() {
  local target_dir="$1"
  echo "  Verified repo config in ${target_dir}:"
  echo "    user.name:       $(git -C "$target_dir" config user.name || echo '<unset>')"
  echo "    user.email:      $(git -C "$target_dir" config user.email || echo '<unset>')"
  echo "    core.sshCommand: $(git -C "$target_dir" config core.sshCommand || echo '<unset>')"
}

clone_single_repo() {
  local label="$1"
  local repo_dir_expanded="$2"
  local key_path="$3"
  local repo_input="$4"
  local default_owner="${5:-$LAST_GH_USER}"

  local clone_url repo_name target_dir
  if [[ "$repo_input" == git@* || "$repo_input" == https://* || "$repo_input" == ssh://* ]]; then
    clone_url="$repo_input"
  elif [[ "$repo_input" == */* ]]; then
    clone_url="git@github.com:${repo_input%.git}.git"
  elif [[ -n "$default_owner" ]]; then
    clone_url="git@github.com:${default_owner}/${repo_input%.git}.git"
  else
    if [[ -n "$CONFIG_FILE" ]]; then
      echo "Skipping '$repo_input': use owner/repo or full URL in config mode."
      return 0
    fi
    read -rp "GitHub username/org for '$repo_input': " gh_owner
    if [[ -z "$gh_owner" ]]; then
      echo "Owner is required. Skipping '$repo_input'."
      return 0
    fi
    clone_url="git@github.com:${gh_owner}/${repo_input%.git}.git"
  fi

  repo_name="$(basename "${clone_url%.git}")"
  target_dir="${repo_dir_expanded%/}/${repo_name}"

  if [[ -d "${target_dir}/.git" ]]; then
    echo "Repo already exists at $target_dir (skipping clone)."
    verify_cloned_repo "$target_dir"
    SUMMARY_REPOS+=("${label}|${target_dir}|existing")
  elif [[ -e "$target_dir" ]]; then
    echo "Path $target_dir already exists and is not a git repo (skipping)."
    SUMMARY_REPOS+=("${label}|${target_dir}|skipped (non-git path)")
  else
    echo "Cloning $clone_url into $target_dir using $label key..."
    if GIT_SSH_COMMAND="ssh -i ${key_path} -o IdentitiesOnly=yes" git clone "$clone_url" "$target_dir"; then
      verify_cloned_repo "$target_dir"
      SUMMARY_REPOS+=("${label}|${target_dir}|cloned")
    else
      echo "Failed to clone $clone_url"
      SUMMARY_REPOS+=("${label}|${target_dir}|failed")
    fi
  fi
}

clone_repos_interactive() {
  local label="$1"
  local repo_dir_expanded="$2"
  local key_path="$3"

  echo
  read -rp "Clone a repo into ${repo_dir_expanded}? [y/N]: " do_clone
  [[ "${do_clone:-N}" =~ ^[Yy]$ ]] || return 0

  read -rp "Has the SSH key for '${label}' been added to GitHub? [y/N]: " key_confirmed
  if [[ ! "${key_confirmed:-N}" =~ ^[Yy]$ ]]; then
    echo "Skipping SSH test and cloning for '${label}' until the key is added to GitHub."
    return 0
  fi

  if ! test_ssh_auth "$label" "$key_path"; then
    read -rp "SSH auth did not succeed yet. Attempt clone anyway? [y/N]: " force_clone
    [[ "${force_clone:-N}" =~ ^[Yy]$ ]] || return 0
  fi

  while true; do
    read -rp "Repo name (owner/repo, or full git@github.com:... URL; blank to finish): " repo_input
    [[ -n "$repo_input" ]] || break
    clone_single_repo "$label" "$repo_dir_expanded" "$key_path" "$repo_input"
  done
}

apply_account() {
  local raw_label="$1"
  local git_name="$2"
  local git_email="$3"
  local repo_dir_input="$4"
  local key_input="$5"
  local repos_csv="${6:-}"
  local interactive="${7:-1}"

  local label
  label="$(echo "$raw_label" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')"
  if [[ -z "$label" ]]; then
    echo "Invalid label. Skipping."
    return 1
  fi

  local repo_dir
  repo_dir="$(ensure_trailing_slash "$repo_dir_input")"
  local repo_dir_expanded
  repo_dir_expanded="$(expand_tilde "$repo_dir")"
  local repo_dir_tilde
  repo_dir_tilde="$(to_tilde_path "$repo_dir_expanded")"

  local account_cfg="$HOME/.gitconfig-${label}"
  local key_path
  key_path="$(expand_tilde "$key_input")"
  local key_tilde
  key_tilde="$(to_tilde_path "$key_path")"

  mkdir -p "$repo_dir_expanded" "$SSH_DIR"
  chmod 700 "$SSH_DIR"

  write_account_config "$account_cfg" "$label" "$git_name" "$git_email" "$key_tilde"

  local include_header="[includeIf \"gitdir:${repo_dir_tilde}\"]"
  if ! grep -Fq "$include_header" "$GITCONFIG_PATH"; then
    cat >> "$GITCONFIG_PATH" <<EOF

# Account: ${label}
${include_header}
	path = ~/.gitconfig-${label}
EOF
    echo "Added includeIf rule for ${repo_dir_tilde} to $GITCONFIG_PATH"
  else
    echo "includeIf rule for ${repo_dir_tilde} already exists in $GITCONFIG_PATH"
  fi

  local key_generated=0
  if [[ -f "$key_path" ]]; then
    echo "SSH key already exists at $key_path (keeping existing key)."
  else
    if [[ "$interactive" -eq 1 ]]; then
      read -rp "Generate new ed25519 SSH key at ${key_tilde}? [Y/n]: " gen_key
      if [[ "${gen_key:-Y}" =~ ^[Yy]$ ]]; then
        ssh-keygen -t ed25519 -C "$git_email" -f "$key_path"
        key_generated=1
      fi
    else
      ssh-keygen -t ed25519 -C "$git_email" -f "$key_path" -N ""
      key_generated=1
    fi
  fi

  if [[ -f "${key_path}.pub" ]]; then
    echo
    echo "Public key for '${label}' GitHub account"
    echo "(GitHub -> Settings -> SSH and GPG keys -> New SSH key):"
    echo
    cat "${key_path}.pub"
    echo
    copy_to_clipboard "${key_path}.pub" || true
  fi

  if [[ "$interactive" -eq 1 && "$key_generated" -eq 1 ]]; then
    read -rp "Press Enter after adding the public key to GitHub (or Ctrl+C to stop)... " _
  fi

  SUMMARY_ACCOUNTS+=("${label}|${repo_dir_tilde}|${key_tilde}|${git_email}")

  if [[ -f "$key_path" ]]; then
    if [[ "$interactive" -eq 1 ]]; then
      clone_repos_interactive "$label" "$repo_dir_expanded" "$key_path"
    elif [[ -n "$repos_csv" ]]; then
      read -rp "Has the SSH key for '${label}' been added to GitHub? [y/N]: " key_confirmed
      if [[ "${key_confirmed:-N}" =~ ^[Yy]$ ]]; then
        if test_ssh_auth "$label" "$key_path"; then
          local IFS=','
          for r in $repos_csv; do
            r="$(echo "$r" | xargs)"
            [[ -n "$r" ]] && clone_single_repo "$label" "$repo_dir_expanded" "$key_path" "$r"
          done
        else
          echo "Skipping clones for '$label' until SSH key is added to GitHub."
        fi
      else
        echo "Skipping SSH test and clones for '$label' until SSH key is added to GitHub."
      fi
    fi
  fi
}

configure_account_interactive() {
  local base_dir="$1"

  echo
  echo "----------------------------------------"
  read -rp "Account label (e.g. personal, work): " raw_label
  local label
  label="$(echo "$raw_label" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')"
  if [[ -z "$label" ]]; then
    echo "Invalid label. Skipping."
    return 1
  fi

  read -rp "Git user.name for '$label': " git_name
  read -rp "Git user.email for '$label': " git_email

  local default_dir
  default_dir="$(ensure_trailing_slash "${base_dir%/}/$label")"
  read -rp "Repo directory for '$label' [$default_dir]: " repo_dir_input
  repo_dir_input="${repo_dir_input:-$default_dir}"

  local default_key_tilde="~/.ssh/id_ed25519_${label}"
  read -rp "SSH key path for '$label' [$default_key_tilde]: " key_input
  key_input="${key_input:-$default_key_tilde}"

  apply_account "$label" "$git_name" "$git_email" "$repo_dir_input" "$key_input" "" 1
}

run_from_config() {
  local cfg="$1"
  [[ -f "$cfg" ]] || { echo "Error: config file not found: $cfg"; exit 1; }

  while IFS='|' read -u 3 -r raw_label git_name git_email repo_dir key_path repos_csv || [[ -n "$raw_label" ]]; do
    # Skip blank lines and comments
    [[ -z "${raw_label// }" || "$raw_label" =~ ^[[:space:]]*# ]] && continue

    local label
    label="$(echo "$raw_label" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')"
    repo_dir="${repo_dir:-~/dev/${label}}"
    key_path="${key_path:-~/.ssh/id_ed25519_${label}}"

    echo
    echo "----------------------------------------"
    echo "Configuring account: $label"
    apply_account "$label" "$git_name" "$git_email" "$repo_dir" "$key_path" "${repos_csv:-}" 0
  done 3< "$cfg"
}

print_summary() {
  echo
  echo "========================================"
  echo "               SUMMARY                  "
  echo "========================================"
  if [[ ${#SUMMARY_ACCOUNTS[@]} -gt 0 ]]; then
    printf "%-14s %-22s %-28s %s\n" "ACCOUNT" "REPO DIR" "SSH KEY" "EMAIL"
    printf "%-14s %-22s %-28s %s\n" "-------" "--------" "-------" "-----"
    local entry
    for entry in "${SUMMARY_ACCOUNTS[@]}"; do
      IFS='|' read -r a_label a_dir a_key a_email <<< "$entry"
      printf "%-14s %-22s %-28s %s\n" "$a_label" "$a_dir" "$a_key" "$a_email"
    done
  fi

  if [[ ${#SUMMARY_REPOS[@]} -gt 0 ]]; then
    echo
    printf "%-14s %-40s %s\n" "ACCOUNT" "REPO PATH" "STATUS"
    printf "%-14s %-40s %s\n" "-------" "---------" "------"
    local rentry
    for rentry in "${SUMMARY_REPOS[@]}"; do
      IFS='|' read -r r_label r_path r_status <<< "$rentry"
      printf "%-14s %-40s %s\n" "$r_label" "$r_path" "$r_status"
    done
  fi
  echo "========================================"
}

run_tests() {
  local tested=0
  local failed=0

  echo "=== Testing GitHub SSH Connections ==="

  if [[ -n "$CONFIG_FILE" ]]; then
    [[ -f "$CONFIG_FILE" ]] || { echo "Error: config file not found: $CONFIG_FILE"; exit 1; }
    while IFS='|' read -r raw_label _git_name _git_email _repo_dir key_path _repos_csv || [[ -n "$raw_label" ]]; do
      [[ -z "${raw_label// }" || "$raw_label" =~ ^[[:space:]]*# ]] && continue
      local label
      label="$(echo "$raw_label" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')"
      key_path="$(expand_tilde "${key_path:-~/.ssh/id_ed25519_${label}}")"
      tested=$((tested + 1))
      if [[ ! -f "$key_path" ]]; then
        echo "[$label] FAIL: SSH key not found at $key_path"
        failed=$((failed + 1))
      elif test_ssh_auth "$label" "$key_path"; then
        echo "[$label] OK"
      else
        echo "[$label] FAIL"
        failed=$((failed + 1))
      fi
    done < "$CONFIG_FILE"
  else
    local cfg
    for cfg in "$HOME"/.gitconfig-*; do
      [[ -f "$cfg" ]] || continue
      local label="${cfg##*/.gitconfig-}"
      local ssh_cmd
      ssh_cmd="$(git config --file "$cfg" core.sshCommand 2>/dev/null || true)"
      [[ -n "$ssh_cmd" ]] || continue
      local key_token
      key_token="$(echo "$ssh_cmd" | sed -nE 's/.*-i[[:space:]]+([^[:space:]]+).*/\1/p')"
      [[ -n "$key_token" ]] || continue
      local key_path
      key_path="$(expand_tilde "$key_token")"
      tested=$((tested + 1))
      if [[ ! -f "$key_path" ]]; then
        echo "[$label] FAIL: SSH key not found at $key_path"
        failed=$((failed + 1))
      elif test_ssh_auth "$label" "$key_path"; then
        echo "[$label] OK"
      else
        echo "[$label] FAIL"
        failed=$((failed + 1))
      fi
    done
  fi

  echo
  if [[ "$tested" -eq 0 ]]; then
    echo "No configured accounts found to test."
    return 1
  fi

  echo "Tested: $tested | Passed: $((tested - failed)) | Failed: $failed"
  [[ "$failed" -eq 0 ]]
}

main() {
  parse_args "$@"

  if [[ "$TEST_ONLY" -eq 1 ]]; then
    run_tests
    exit $?
  fi

  backup_gitconfig
  ensure_base_gitconfig

  if [[ -n "$CONFIG_FILE" ]]; then
    echo "=== Multi-Account GitHub Setup (config mode) ==="
    run_from_config "$CONFIG_FILE"
  else
    echo "=== Multi-Account GitHub Setup ==="
    read -rp "Base directory for repos [~/dev]: " base_dir_input
    local base_dir="${base_dir_input:-~/dev}"

    while true; do
      configure_account_interactive "$base_dir" || true
      read -rp "Add another GitHub account? [y/N]: " more
      [[ "${more:-N}" =~ ^[Yy]$ ]] || break
    done
  fi

  print_summary
}

main "$@"

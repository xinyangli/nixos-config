#!/usr/bin/env bash
set -euo pipefail

# One-shot, idempotent Home Manager bootstrap for ephemeral Linux devboxes.
#
# Usage:
#   ./scripts/bootstrap-devbox.sh
#   curl -fsSL https://raw.githubusercontent.com/xinyangli/nixos-config/deploy-next/scripts/bootstrap-devbox.sh | bash
#
# Optional overrides (env vars or ~/.config/devbox/env, kept untracked):
#   DEVBOX_ENV_FILE                    Local untracked env file (default: ~/.config/devbox/env)
#   DEVBOX_FLAKE                       Flake reference (default: local repo if run from checkout, else github:xinyangli/nixos-config)
#   DEVBOX_HM_CONFIG                   homeConfigurations name (default: xin-devbox)
#   DEVBOX_HM_BACKUP_EXT               Backup extension for home-manager -b (default: hm-bak-<timestamp>)
#   DEVBOX_NIX_EXTRA_SUBSTITUTERS      Space-separated extra binary caches
#   DEVBOX_NIX_EXTRA_TRUSTED_KEYS      Space-separated extra trusted public keys
#   DEVBOX_GIT_NAME / DEVBOX_GIT_EMAIL Override git user identity (otherwise preserves /etc/gitconfig if set)
#   DEVBOX_ROOTLESS_NIX_DIR            Store dir for nix-user-chroot fallback (default: ~/.nix)
#   DEVBOX_NIX_USER_CHROOT_VERSION     Release tag for nix-user-chroot (default: 1.2.2)

readonly DEFAULT_FLAKE="github:xinyangli/nixos-config"
readonly NUMTIDE_CACHE="https://cache.numtide.com"
readonly NUMTIDE_KEY="niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="

log()  { printf '[devbox] %s\n' "$*"; }
warn() { printf '[devbox] WARNING: %s\n' "$*" >&2; }
die()  { printf '[devbox] ERROR: %s\n' "$*" >&2; exit 1; }

declare -a SUMMARY=()
record() { SUMMARY+=("$*"); }

require_linux() {
  local os
  os="$(uname -s)"
  [[ "$os" == "Linux" ]] || die "This bootstrap script targets Linux devboxes (detected: $os)."
}

load_local_env() {
  local env_file="${DEVBOX_ENV_FILE:-$HOME/.config/devbox/env}"
  if [[ -r "$env_file" ]]; then
    log "Loading local env overrides from $env_file"
    # shellcheck disable=SC1090
    source "$env_file"
    record "Loaded local env file: $env_file"
  fi
}

resolve_flake() {
  if [[ -n "${DEVBOX_FLAKE:-}" ]]; then
    printf '%s' "$DEVBOX_FLAKE"
    return
  fi

  local script_path="${BASH_SOURCE[0]:-}"
  if [[ -n "$script_path" && -f "$script_path" ]]; then
    local repo_dir
    repo_dir="$(cd "$(dirname "$script_path")/.." && pwd)"
    if [[ -f "$repo_dir/flake.nix" ]]; then
      printf '%s' "$repo_dir"
      return
    fi
  fi

  printf '%s' "$DEFAULT_FLAKE"
}

source_nix_profile() {
  local p
  for p in \
    "/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh" \
    "$HOME/.nix-profile/etc/profile.d/nix.sh" \
    "$HOME/.local/state/nix/profile/etc/profile.d/nix.sh"; do
    if [[ -r "$p" ]]; then
      # shellcheck disable=SC1090
      source "$p"
      if command -v nix >/dev/null 2>&1; then
        return 0
      fi
    fi
  done
  return 1
}

ensure_nix_conf_flakes() {
  local conf_dir="$HOME/.config/nix"
  local conf_file="$conf_dir/nix.conf"
  mkdir -p "$conf_dir"
  if [[ -f "$conf_file" ]] && grep -Eq '^[[:space:]]*(extra-)?experimental-features[[:space:]]*=.*flakes' "$conf_file"; then
    return 0
  fi
  log "Enabling nix-command and flakes in $conf_file"
  printf '\nextra-experimental-features = nix-command flakes\n' >> "$conf_file"
  record "Enabled flakes + nix-command in $conf_file"
}

install_nix_user_chroot() {
  local chroot_bin="$HOME/.local/bin/nix-user-chroot"
  local nix_dir="${DEVBOX_ROOTLESS_NIX_DIR:-$HOME/.nix}"
  local ver="${DEVBOX_NIX_USER_CHROOT_VERSION:-1.2.2}"
  local arch url

  command -v unshare >/dev/null 2>&1 && unshare -Ur true 2>/dev/null \
    || die "No root/sudo and unprivileged user namespaces are unavailable; cannot install Nix rootlessly."

  case "$(uname -m)" in
    x86_64)  arch="x86_64-unknown-linux-musl" ;;
    aarch64) arch="aarch64-unknown-linux-musl" ;;
    *)       die "Unsupported architecture for nix-user-chroot: $(uname -m)" ;;
  esac

  mkdir -p "$HOME/.local/bin" "$nix_dir"
  if [[ ! -x "$chroot_bin" ]]; then
    url="https://github.com/nix-community/nix-user-chroot/releases/download/${ver}/nix-user-chroot-bin-${ver}-${arch}"
    log "Downloading nix-user-chroot ($ver, $arch) to $chroot_bin"
    curl -fsSL "$url" -o "$chroot_bin"
    chmod +x "$chroot_bin"
  fi

  if [[ ! -x "$nix_dir/var/nix/profiles/default/bin/nix" && ! -x "$HOME/.nix-profile/bin/nix" ]]; then
    log "Installing single-user Nix inside rootless nix-user-chroot ($nix_dir)"
    "$chroot_bin" "$nix_dir" bash -c 'curl -fsSL https://nixos.org/nix/install | sh -s -- --no-daemon --yes'
    record "Installed rootless Nix via nix-user-chroot ($nix_dir)"
  else
    record "Reused existing rootless Nix store ($nix_dir)"
  fi

  export DEVBOX_USE_CHROOT=1
  export DEVBOX_CHROOT_BIN="$chroot_bin"
  export DEVBOX_CHROOT_DIR="$nix_dir"
}

ensure_nix() {
  if command -v nix >/dev/null 2>&1 || source_nix_profile; then
    log "Nix already available: $(nix --version)"
    record "Nix already installed ($(nix --version))"
    ensure_nix_conf_flakes
    return 0
  fi

  # Reuse an existing rootless nix-user-chroot store if present
  local chroot_bin="$HOME/.local/bin/nix-user-chroot"
  local nix_dir="${DEVBOX_ROOTLESS_NIX_DIR:-$HOME/.nix}"
  if [[ -x "$chroot_bin" && -d "$nix_dir/store" ]]; then
    log "Found existing rootless Nix store at $nix_dir"
    export DEVBOX_USE_CHROOT=1
    export DEVBOX_CHROOT_BIN="$chroot_bin"
    export DEVBOX_CHROOT_DIR="$nix_dir"
    ensure_nix_conf_flakes
    record "Reused existing rootless Nix store ($nix_dir)"
    return 0
  fi

  command -v curl >/dev/null 2>&1 || die "curl is required to install Nix."

  local installer_args=("--yes")
  if [[ "$(id -u)" -eq 0 ]]; then
    if [[ -d /run/systemd/system ]]; then
      installer_args=("--daemon" "--yes")
      log "Installing multi-user Nix (root + systemd)"
    else
      installer_args=("--no-daemon" "--yes")
      log "Installing single-user Nix (root, no systemd)"
    fi
    curl -fsSL https://nixos.org/nix/install | sh -s -- "${installer_args[@]}"
    record "Installed Nix (${installer_args[0]})"
  elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
    if [[ -d /run/systemd/system ]]; then
      installer_args=("--daemon" "--yes")
      log "Installing multi-user Nix (sudo + systemd)"
      curl -fsSL https://nixos.org/nix/install | sh -s -- "${installer_args[@]}"
    else
      installer_args=("--no-daemon" "--yes")
      log "Creating /nix with sudo and installing single-user Nix (no systemd)"
      sudo mkdir -m 0755 -p /nix
      sudo chown "$(id -u):$(id -g)" /nix
      curl -fsSL https://nixos.org/nix/install | sh -s -- "${installer_args[@]}"
    fi
    record "Installed Nix (${installer_args[0]})"
  elif [[ -d /nix && -w /nix ]]; then
    log "Installing single-user Nix into writable /nix (no root)"
    curl -fsSL https://nixos.org/nix/install | sh -s -- --no-daemon --yes
    record "Installed single-user Nix into writable /nix"
  else
    log "No root/sudo and /nix is not writable; falling back to rootless nix-user-chroot"
    install_nix_user_chroot
  fi

  if [[ "${DEVBOX_USE_CHROOT:-0}" != "1" ]]; then
    source_nix_profile || die "Nix installed, but could not locate nix on PATH."
  fi
  ensure_nix_conf_flakes
}

preserve_git_identity() {
  local local_git="$HOME/.config/git/config.local"
  if [[ -f "$local_git" ]]; then
    record "Kept existing $local_git"
    return 0
  fi

  local name="${DEVBOX_GIT_NAME:-}"
  local email="${DEVBOX_GIT_EMAIL:-}"
  if [[ -z "$email" ]] && command -v git >/dev/null 2>&1; then
    email="$(git config --system --get user.email 2>/dev/null || true)"
    if [[ -z "$name" ]]; then
      name="$(git config --system --get user.name 2>/dev/null || true)"
    fi
  fi

  if [[ -n "$email" || -n "$name" ]]; then
    mkdir -p "$(dirname "$local_git")"
    {
      echo "# Local untracked git identity override (generated by bootstrap-devbox.sh)"
      echo "[user]"
      [[ -n "$name" ]]  && printf '\tname = %s\n' "$name"
      [[ -n "$email" ]] && printf '\temail = %s\n' "$email"
    } > "$local_git"
    log "Wrote machine/env git identity to $local_git"
    record "Preserved git identity in $local_git"
  fi
}

run_home_manager() {
  local flake="$1"
  local hm_config="$2"
  local backup_ext="$3"

  local substituters="$NUMTIDE_CACHE"
  local trusted_keys="$NUMTIDE_KEY"
  [[ -n "${DEVBOX_NIX_EXTRA_SUBSTITUTERS:-}" ]] && substituters="$substituters $DEVBOX_NIX_EXTRA_SUBSTITUTERS"
  [[ -n "${DEVBOX_NIX_EXTRA_TRUSTED_KEYS:-}" ]] && trusted_keys="$trusted_keys $DEVBOX_NIX_EXTRA_TRUSTED_KEYS"

  export XIN_FLAKES_HM_USERNAME="${XIN_FLAKES_HM_USERNAME:-$USER}"
  export XIN_FLAKES_HM_HOME="${XIN_FLAKES_HM_HOME:-$HOME}"

  local -a nix_opts=(
    --option extra-experimental-features "nix-command flakes"
    --option extra-substituters "$substituters"
    --option extra-trusted-public-keys "$trusted_keys"
  )
  local -a hm_args=(
    switch
    --flake "${flake}#${hm_config}"
    --impure
    -b "$backup_ext"
  )

  log "Activating Home Manager configuration ${flake}#${hm_config} (user=$XIN_FLAKES_HM_USERNAME, home=$XIN_FLAKES_HM_HOME, backup=.$backup_ext)"

  if [[ "${DEVBOX_USE_CHROOT:-0}" == "1" ]]; then
    "$DEVBOX_CHROOT_BIN" "$DEVBOX_CHROOT_DIR" env \
      XIN_FLAKES_HM_USERNAME="$XIN_FLAKES_HM_USERNAME" \
      XIN_FLAKES_HM_HOME="$XIN_FLAKES_HM_HOME" \
      DEVBOX_SUBSTITUTERS="$substituters" \
      DEVBOX_TRUSTED_KEYS="$trusted_keys" \
      bash -lc '
        for p in "$HOME/.nix-profile/etc/profile.d/nix.sh" "$HOME/.local/state/nix/profile/etc/profile.d/nix.sh"; do
          [ -r "$p" ] && . "$p" && break
        done
        if command -v home-manager >/dev/null 2>&1; then
          exec home-manager "$@" \
            --option extra-experimental-features "nix-command flakes" \
            --option extra-substituters "$DEVBOX_SUBSTITUTERS" \
            --option extra-trusted-public-keys "$DEVBOX_TRUSTED_KEYS"
        else
          exec nix run \
            --option extra-experimental-features "nix-command flakes" \
            --option extra-substituters "$DEVBOX_SUBSTITUTERS" \
            --option extra-trusted-public-keys "$DEVBOX_TRUSTED_KEYS" \
            github:nix-community/home-manager -- "$@" \
            --option extra-experimental-features "nix-command flakes" \
            --option extra-substituters "$DEVBOX_SUBSTITUTERS" \
            --option extra-trusted-public-keys "$DEVBOX_TRUSTED_KEYS"
        fi
      ' _ "${hm_args[@]}"
  elif command -v home-manager >/dev/null 2>&1; then
    home-manager "${hm_args[@]}" "${nix_opts[@]}"
  else
    nix run "${nix_opts[@]}" github:nix-community/home-manager -- "${hm_args[@]}" "${nix_opts[@]}"
  fi

  record "Activated Home Manager: ${flake}#${hm_config} (backup suffix: .$backup_ext)"
}

main() {
  require_linux
  load_local_env

  local flake hm_config backup_ext
  flake="$(resolve_flake)"
  hm_config="${DEVBOX_HM_CONFIG:-xin-devbox}"
  backup_ext="${DEVBOX_HM_BACKUP_EXT:-hm-bak-$(date +%Y%m%d-%H%M%S)}"

  ensure_nix
  preserve_git_identity
  run_home_manager "$flake" "$hm_config" "$backup_ext"

  echo ""
  log "Done. Summary:"
  local item
  for item in "${SUMMARY[@]}"; do
    printf '  - %s\n' "$item"
  done
  if [[ "${DEVBOX_USE_CHROOT:-0}" == "1" ]]; then
    log "Rootless Nix is active via: $DEVBOX_CHROOT_BIN $DEVBOX_CHROOT_DIR bash -l"
  else
    log "Start a new login shell (e.g. 'exec bash -l' or 'fish') to pick up updated environment and PATH."
  fi
}

main "$@"

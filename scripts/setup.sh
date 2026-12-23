#!/usr/bin/env bash
set -euo pipefail

# --- prerequisites ---
sudo pacman -S --needed --noconfirm git base-devel curl

# =====================================================================
# Dotfiles: alacritty, fuzzel, hypr (+ package lists)
# Set DOTFILES_REPO to your repo URL, or put the dotfiles in $DOTFILES_DIR already.
#   DOTFILES_REPO=https://github.com/you/dotfiles.git ./setup.sh
# =====================================================================
SCRIPT_REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_DOTFILES_DIR="$HOME/dotfiles"
if [ -f "$SCRIPT_REPO_DIR/alias.zsh" ] || [ -f "$SCRIPT_REPO_DIR/functions.zsh" ]; then
  DEFAULT_DOTFILES_DIR="$SCRIPT_REPO_DIR"
fi

DOTFILES_DIR="${DOTFILES_DIR:-$DEFAULT_DOTFILES_DIR}"
DOTFILES_REPO="${DOTFILES_REPO:-}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

if [ ! -d "$DOTFILES_DIR" ] && [ -n "$DOTFILES_REPO" ]; then
  git clone "$DOTFILES_REPO" "$DOTFILES_DIR"
fi

# Run separately too: bash -x scripts/setup_zsh.sh [dotfiles-directory]
"$SCRIPT_REPO_DIR/scripts/setup_zsh.sh" "$DOTFILES_DIR"

if [ ! -d "$DOTFILES_DIR" ]; then
  echo "No dotfiles found at $DOTFILES_DIR and DOTFILES_REPO is not set; skipping other setup." >&2
  echo "Done (zsh only). Log out and back in, or run: exec zsh"
  exit 0
fi

# --- install yay ---
if ! command -v yay >/dev/null 2>&1; then
  tmp="$(mktemp -d)"
  git clone https://aur.archlinux.org/yay.git "$tmp/yay"
  (cd "$tmp/yay" && makepkg -si --noconfirm)
  rm -rf "$tmp"
fi

# --- packages: use your lists if present, otherwise a minimal set ---
strip_list() { grep -v -e '^[[:space:]]*#' -e '^[[:space:]]*$' "$1"; }

if [ -f "$DOTFILES_DIR/pkglist_repo.txt" ]; then
  mapfile -t repo_packages < <(strip_list "$DOTFILES_DIR/pkglist_repo.txt")
  if [ "${#repo_packages[@]}" -gt 0 ]; then
    sudo pacman -S --needed --noconfirm "${repo_packages[@]}"
  fi
else
  sudo pacman -S --needed --noconfirm hyprland hypridle hyprlock hyprpaper alacritty fuzzel
fi

if [ -f "$DOTFILES_DIR/pkglist_aur.txt" ]; then
  strip_list "$DOTFILES_DIR/pkglist_aur.txt" | xargs -r yay -S --needed --noconfirm
fi

# --- link configs into ~/.config (existing ones are backed up, not deleted) ---
mkdir -p "$CONFIG_DIR"
stamp="$(date +%Y%m%d-%H%M%S)"
for name in alacritty fuzzel hypr; do
  src="$DOTFILES_DIR/$name"
  dest="$CONFIG_DIR/$name"
  [ -d "$src" ] || { echo "skip: $src not found" >&2; continue; }
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    [ "$(readlink -f "$dest")" = "$(readlink -f "$src")" ] && continue
    mv "$dest" "$dest.bak.$stamp"
  fi
  ln -s "$src" "$dest"
done

# scripts/ is made executable but NOT run (setup_tracking.sh: run it yourself if you want it)
[ -d "$DOTFILES_DIR/scripts" ] && chmod +x "$DOTFILES_DIR"/scripts/*.sh

echo "Done. Log out and back in, or run: exec zsh. Then start Hyprland."
#!/usr/bin/env bash
set -Eeuo pipefail

trap 'status=$?; printf "setup_zsh.sh: failed at line %s (exit %s): %s\n" "$LINENO" "$status" "$BASH_COMMAND" >&2; exit "$status"' ERR

SCRIPT_REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOTFILES_DIR="${1:-$SCRIPT_REPO_DIR}"
if [ "$#" -gt 1 ]; then
  echo "Usage: $0 [dotfiles-directory]" >&2
  exit 2
fi

echo "Setting up zsh (dotfiles: $DOTFILES_DIR)"
sudo pacman -S --needed --noconfirm zsh git curl

ZSH_BIN="$(command -v zsh || true)"
if [ -z "$ZSH_BIN" ]; then
  echo "zsh package installation completed, but zsh is not on PATH." >&2
  exit 1
fi
"$ZSH_BIN" --version

installer=""
cleanup() {
  if [ -n "$installer" ]; then
    rm -f "$installer"
  fi
}
trap cleanup EXIT

if [ ! -d "$HOME/.oh-my-zsh" ]; then
  installer="$(mktemp)"
  curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o "$installer"
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh "$installer"
fi
if [ ! -d "$HOME/.oh-my-zsh" ]; then
  echo "Oh My Zsh installation did not create $HOME/.oh-my-zsh." >&2
  exit 1
fi

ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
mkdir -p "$ZSH_CUSTOM/themes" "$ZSH_CUSTOM/plugins"

if [ ! -d "$ZSH_CUSTOM/themes/powerlevel10k" ]; then
  git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$ZSH_CUSTOM/themes/powerlevel10k"
fi
if [ ! -d "$ZSH_CUSTOM/plugins/zsh-autosuggestions" ]; then
  git clone https://github.com/zsh-users/zsh-autosuggestions "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
fi
if [ ! -d "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" ]; then
  git clone https://github.com/zsh-users/zsh-syntax-highlighting "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
fi

if [ ! -f "$HOME/.zshrc" ]; then
  template="$HOME/.oh-my-zsh/templates/zshrc.zsh-template"
  if [ ! -f "$template" ]; then
    echo "Oh My Zsh zshrc template not found: $template" >&2
    exit 1
  fi
  cp "$template" "$HOME/.zshrc"
fi

# Ensure settings occur before Oh My Zsh is loaded, even in a custom zshrc.
zshrc_tmp="$(mktemp)"
awk '
  /^[[:space:]]*ZSH_THEME=/ || /^[[:space:]]*plugins=/ { next }
  /^[[:space:]]*source .*oh-my-zsh\.sh/ && !configured {
    print "ZSH_THEME=\"powerlevel10k/powerlevel10k\""
    print "plugins=(git zsh-autosuggestions zsh-syntax-highlighting)"
    configured = 1
    found_loader = 1
  }
  { print }
  END {
    if (!configured) {
      print "ZSH_THEME=\"powerlevel10k/powerlevel10k\""
      print "plugins=(git zsh-autosuggestions zsh-syntax-highlighting)"
    }
    if (!found_loader) print "source \"$ZSH/oh-my-zsh.sh\""
  }
' "$HOME/.zshrc" > "$zshrc_tmp"
cat "$zshrc_tmp" > "$HOME/.zshrc"
rm -f "$zshrc_tmp"

zshrc_tmp="$(mktemp)"
awk '
  /# >>> dotfiles zsh >>>/ { in_block = 1; next }
  /# <<< dotfiles zsh <<</ { in_block = 0; next }
  !in_block { print }
' "$HOME/.zshrc" > "$zshrc_tmp"
cat "$zshrc_tmp" > "$HOME/.zshrc"
rm -f "$zshrc_tmp"

cat >> "$HOME/.zshrc" <<EOF

# >>> dotfiles zsh >>>
[ -f "$DOTFILES_DIR/alias.zsh" ] && source "$DOTFILES_DIR/alias.zsh"
[ -f "$DOTFILES_DIR/functions.zsh" ] && source "$DOTFILES_DIR/functions.zsh"
# <<< dotfiles zsh <<<
EOF

current_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
if [ "$current_shell" != "$ZSH_BIN" ]; then
  chsh -s "$ZSH_BIN"
fi

echo "zsh setup complete. Config: $HOME/.zshrc"

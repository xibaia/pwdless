# shellcheck shell=sh disable=SC3043
# `pwdless completion install|uninstall|path [fish|zsh|bash]`: manages shell completion files.

completion_file() {
  case $1 in
    fish) printf 'pwdless.fish\n' ;;
    zsh) printf '_pwdless\n' ;;
    bash) printf 'pwdless\n' ;;
    *) return 1 ;;
  esac
}

# Where each shell picks up completions on its own.
completion_target() {
  case $1 in
    fish)
      printf '%s/.config/fish/completions/pwdless.fish\n' "$HOME"
      ;;
    zsh)
      # oh-my-zsh adds this directory to fpath only when the user's .zshrc says so; see the hint below.
      if [ -d "$HOME/.oh-my-zsh" ]; then
        printf '%s/.oh-my-zsh/custom/completions/_pwdless\n' "$HOME"
      else
        printf '%s/.zsh/completions/_pwdless\n' "$HOME"
      fi
      ;;
    bash)
      printf '%s/bash-completion/completions/pwdless\n' "${XDG_DATA_HOME:-$HOME/.local/share}"
      ;;
    *) return 1 ;;
  esac
}

# True when the file was put there by this command, as opposed to something the user wrote.
completion_is_ours() {
  # shellcheck disable=SC2016
  grep -qsiF 'written by `pwdless completion install`' "$1"
}

completion_bash_available() {
  [ -n "${BASH_COMPLETION:-}" ] ||
    [ -f /opt/homebrew/etc/profile.d/bash_completion.sh ] ||
    [ -f /usr/local/etc/profile.d/bash_completion.sh ] ||
    [ -d "${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion" ]
}

# Prints the shells found on this machine, one per line.
completion_detect() {
  local found=''
  if command -v fish > /dev/null 2>&1; then found="$found fish"; fi
  if [ -f "$HOME/.zshrc" ]; then found="$found zsh"; fi
  if completion_bash_available; then found="$found bash"; fi
  printf '%s\n' "${found# }"
}

# zsh does not scan any user directory for completion functions by default.
completion_zsh_hint() {
  local dir marker
  dir=$(dirname "$(completion_target zsh)")
  marker=${dir#"$HOME"/}
  if ! grep -qs -- "$marker" "$HOME/.zshrc"; then
    printf 'zsh: add this line to ~/.zshrc, before oh-my-zsh or compinit is loaded:\n'
    # shellcheck disable=SC2016
    printf '  fpath=("%s" $fpath)\n' "$dir"
  fi
}

completion_install() {
  local target source_file
  target=$(completion_target "$1") || usage_error "unsupported shell: $1"
  source_file=$PWDLESS_ROOT/completions/$(completion_file "$1")
  if [ -e "$target" ] && ! completion_is_ours "$target"; then
    warn "kept $target: it was not written by pwdless"
    return 1
  fi
  mkdir -p "$(dirname "$target")" || die "cannot create $(dirname "$target")"
  cp "$source_file" "$target"
  printf 'Installed %s completions: %s\n' "$1" "$target"
  case $1 in
    zsh) completion_zsh_hint ;;
    bash)
      completion_bash_available ||
        warn "bash-completion does not seem to be installed; pwdless's bash completions stay inactive until it is"
      ;;
  esac
}

completion_uninstall() {
  local target
  target=$(completion_target "$1") || return 0
  if [ -e "$target" ] && completion_is_ours "$target"; then
    rm -f "$target"
    printf 'Removed %s completions: %s\n' "$1" "$target"
  fi
}

cmd_completion() {
  local action shells='' shell='' status=0

  action=${1:-}
  case $action in
    install | uninstall | path) shift ;;
    *) usage_error "usage: pwdless completion <install|uninstall|path> [fish|zsh|bash]" ;;
  esac

  shells=$*
  if [ -z "$shells" ]; then
    if [ "$action" = path ]; then shells='fish zsh bash'; else shells=$(completion_detect); fi
  fi
  if [ -z "$shells" ]; then
    printf 'No shell with completion support was found. To install anyway: pwdless completion install fish|zsh|bash\n'
    return 0
  fi

  for shell in $shells; do
    case $action in
      install) completion_install "$shell" || status=1 ;;
      uninstall) completion_uninstall "$shell" ;;
      path) printf '%-5s %s\n' "$shell" "$(completion_target "$shell" || printf 'unsupported\n')" ;;
    esac
  done
  return "$status"
}

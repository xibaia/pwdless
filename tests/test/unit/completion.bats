#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  detach_stdin
  fish_file="$HOME/.config/fish/completions/pwdless.fish"
}

@test "completion path names the file for each shell" {
  run "$PWDLESS" completion path
  [ "$status" -eq 0 ]
  [[ "$output" == *"$HOME/.config/fish/completions/pwdless.fish"* ]]
  [[ "$output" == *"$HOME/.zsh/completions/_pwdless"* ]]
  [[ "$output" == *"$HOME/.local/share/bash-completion/completions/pwdless"* ]]
}

@test "oh-my-zsh users get the zsh completion where their setup can find it" {
  mkdir -p "$HOME/.oh-my-zsh"
  run "$PWDLESS" completion path zsh
  [[ "$output" == *"$HOME/.oh-my-zsh/custom/completions/_pwdless"* ]]
}

@test "completion install writes the file, also on a second run" {
  run "$PWDLESS" completion install fish
  [ "$status" -eq 0 ]
  grep -qi 'written by `pwdless completion install`' "$fish_file"
  echo '# local tweak' >>"$fish_file"
  run "$PWDLESS" completion install fish
  [ "$status" -eq 0 ]
  ! grep -q 'local tweak' "$fish_file"
}

@test "completion install tells zsh users what to add to .zshrc, once" {
  touch "$HOME/.zshrc"
  run "$PWDLESS" completion install zsh
  [ "$status" -eq 0 ]
  grep -qF -- "fpath=(\"$HOME/.zsh/completions\" \$fpath)" <<<"$output"
  printf 'fpath=("%s/.zsh/completions" $fpath)\n' "$HOME" >>"$HOME/.zshrc"
  run "$PWDLESS" completion install zsh
  [[ "$output" != *'.zshrc'* ]]
}

@test "completion install keeps a file that is not pwdless's" {
  mkdir -p "$(dirname "$fish_file")"
  printf '# my own completions\n' >"$fish_file"
  run "$PWDLESS" completion install fish
  [ "$status" -eq 1 ]
  [[ "$output" == *'kept'*'not written by pwdless'* ]]
  [ "$(cat "$fish_file")" = '# my own completions' ]
}

@test "completion uninstall removes only a file pwdless wrote" {
  "$PWDLESS" completion install fish
  run "$PWDLESS" completion uninstall fish
  [ "$status" -eq 0 ]
  [ ! -e "$fish_file" ]

  mkdir -p "$(dirname "$fish_file")"
  printf '# my own completions\n' >"$fish_file"
  run "$PWDLESS" completion uninstall fish
  [ "$status" -eq 0 ]
  [ "$(cat "$fish_file")" = '# my own completions' ]
}

@test "without a shell on the machine, completion install has nothing to do" {
  # Leave only system tools on PATH, so that no fish shows up.
  PATH="/usr/bin:/bin:/usr/sbin:/sbin" run "$PWDLESS" completion install
  [ "$status" -eq 0 ]
  [[ "$output" == 'No shell with completion support was found.'* ]]
}

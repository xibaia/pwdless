#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
  target="$BATS_TEST_TMPDIR/synced dir"
}

@test "sync init moves the data directory and links to it" {
  add_host demo --host 192.0.2.10
  run "$PWDLESS" sync init "$target"
  [ "$status" -eq 0 ]
  [ -L "$HOME/.config/pwdless" ]
  [ "$(cd "$HOME/.config/pwdless" && pwd -P)" = "$(cd "$target" && pwd -P)" ]
  [ -f "$target/hosts/demo.conf" ]
  [ "$(mode_of "$target")" = 700 ]
  [ "$(mode_of "$target/hosts/demo.conf")" = 600 ]
  run "$PWDLESS" list
  [[ "$output" == *"demo"* ]]
}

@test "sync init onto a fresh Mac just creates the link" {
  run "$PWDLESS" sync init "$target"
  [ "$status" -eq 0 ]
  [ -L "$HOME/.config/pwdless" ]
  run "$PWDLESS" list
  [ "$status" -eq 0 ]
}

@test "sync init refuses a directory that is not empty" {
  add_host demo --host 192.0.2.10
  mkdir -p "$target"
  touch "$target/something"
  run "$PWDLESS" sync init "$target"
  [ "$status" -eq 1 ]
  [ ! -L "$HOME/.config/pwdless" ]
  [ -f "$HOME/.config/pwdless/hosts/demo.conf" ]
}

@test "sync init refuses the data directory itself, and leaves it as it was" {
  add_host demo --host 192.0.2.10
  run "$PWDLESS" sync init "$HOME/.config/pwdless"
  [ "$status" -eq 1 ]
  [[ "$output" == *"pwdless's data directory itself"* ]]
  [ ! -L "$HOME/.config/pwdless" ]
  [ -f "$HOME/.config/pwdless/hosts/demo.conf" ]
  # On a fresh Mac the directory does not exist yet, and must not be left behind.
  rm -rf "$HOME/.config/pwdless"
  run "$PWDLESS" sync init "$HOME/.config/pwdless"
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/.config/pwdless" ]
}

@test "sync init refuses a directory inside the data directory" {
  # The copy would nest the directory inside itself until the path grows too long.
  add_host demo --host 192.0.2.10
  run "$PWDLESS" sync init "$HOME/.config/pwdless/synced"
  [ "$status" -eq 1 ]
  [[ "$output" == *"lies inside it"* ]]
  [ ! -e "$HOME/.config/pwdless/synced" ]
  [ ! -L "$HOME/.config/pwdless" ]
  [ "$(find "$HOME/.config/pwdless" -type d | wc -l | tr -d ' ')" = 2 ]
  [ -f "$HOME/.config/pwdless/hosts/demo.conf" ]
}

@test "sync init refuses to run twice" {
  run "$PWDLESS" sync init "$target"
  [ "$status" -eq 0 ]
  run "$PWDLESS" sync init "$BATS_TEST_TMPDIR/elsewhere"
  [ "$status" -eq 1 ]
  [[ "$output" == *'already syncs'* ]]
}

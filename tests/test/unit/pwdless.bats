#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  detach_stdin
}

@test "without arguments prints usage" {
  run "$PWDLESS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"pwdless <alias>"* ]]
}

@test "--version prints the version" {
  run "$PWDLESS" --version
  [ "$status" -eq 0 ]
  [[ "$output" == pwdless\ * ]]
}

@test "help prints usage" {
  run "$PWDLESS" help
  [ "$status" -eq 0 ]
  [[ "$output" == *"pwdless add <alias>"* ]]
}

@test "an unknown option is a usage error" {
  run "$PWDLESS" --nope
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown option: --nope"* ]]
}

@test "works through a symlink, as from a bin directory on PATH" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  ln -s "$PWDLESS" "$BATS_TEST_TMPDIR/bin/linked"
  run "$BATS_TEST_TMPDIR/bin/linked" --version
  [ "$status" -eq 0 ]
  [[ "$output" == pwdless\ * ]]
}

#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
  host_file="$HOME/.config/pwdless/hosts/demo.conf"
}

@test "rm removes the host and its password" {
  add_host demo --host 192.0.2.10
  run "$PWDLESS" rm demo --yes
  [ "$status" -eq 0 ]
  [ ! -e "$host_file" ]
  ! grep -q 'pwdless/demo' "$FAKE_KEYCHAIN"
}

@test "rm needs confirmation, which a terminal-less caller cannot give" {
  add_host demo --host 192.0.2.10
  run "$PWDLESS" rm demo
  [ "$status" -ne 0 ]
  [ -e "$host_file" ]
  grep -q 'pwdless/demo' "$FAKE_KEYCHAIN"
}

@test "rm refuses an unknown host" {
  run "$PWDLESS" rm nowhere --yes
  [ "$status" -eq 1 ]
}

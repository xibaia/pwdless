#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
}

config() { printf '%s\n' "$HOME/.ssh/config"; }

@test "doctor fails while ~/.ssh/config does not include pwdless's host files" {
  run "$PWDLESS" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *FAIL*'does not include pwdless'"'"'s host files'* ]]
}

@test "doctor passes for a properly added host" {
  add_host demo --host 192.0.2.10
  run "$PWDLESS" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == ok*'demo (192.0.2.10): password stored'* ]]
  [[ "$output" != *FAIL* ]]
}

@test "doctor reports a host whose password is missing" {
  add_host demo --host 192.0.2.10
  drop_password demo
  run "$PWDLESS" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *FAIL*'demo: no password in the Keychain'* ]]
}

@test "doctor reports a host that another Host block in the user's config shadows" {
  add_host demo --host 192.0.2.10
  include=$(head -n 1 "$(config)")
  printf 'Host demo\n  HostName 203.0.113.9\n%s\n' "$include" > "$(config)"
  run "$PWDLESS" doctor
  [ "$status" -eq 1 ]
  [[ "$output" == *FAIL*"demo: ssh would connect to 203.0.113.9"* ]]
}

@test "doctor warns about a data directory other users can read" {
  add_host demo --host 192.0.2.10
  chmod 755 "$HOME/.config/pwdless"
  run "$PWDLESS" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *warn*'readable by other users'* ]]
}

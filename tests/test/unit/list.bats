#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
}

@test "list says so when there are no hosts" {
  run "$PWDLESS" list
  [ "$status" -eq 0 ]
  [[ "$output" == 'No hosts yet.'* ]]
}

@test "list shows each host with its address and whether a password is stored" {
  add_host demo --host 192.0.2.10 --user alice --port 2222
  add_host other --host 192.0.2.11
  run "$PWDLESS" list
  [ "$status" -eq 0 ]
  [[ "$output" == *"demo"*"alice@192.0.2.10:2222"*"stored"* ]]
  [[ "$output" == *"other"*"stored"* ]]
}

@test "list marks a host whose password is missing" {
  add_host demo --host 192.0.2.10
  drop_password demo
  run "$PWDLESS" list
  [ "$status" -eq 0 ]
  [[ "$output" == *"demo"*"MISSING"* ]]
}

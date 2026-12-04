#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
}

@test "pwdless <alias> runs ssh with pwdless set up as its askpass program" {
  add_host Demo --host 192.0.2.10 --user alice --port 2222
  run "$PWDLESS" Demo uptime -p
  [ "$status" -eq 0 ]
  run cat "$FAKE_SSH_LOG"
  grep -qx 'args: -o NumberOfPasswordPrompts=1 -- Demo uptime -p' <<<"$output"
  grep -qx 'pid kept: yes' <<<"$output"
  grep -qx "SSH_ASKPASS=$PWDLESS" <<<"$output"
  grep -qx 'SSH_ASKPASS_REQUIRE=force' <<<"$output"
  grep -qx 'PWDLESS_ASKPASS=1' <<<"$output"
  grep -qx 'PWDLESS_HOST=Demo' <<<"$output"
  grep -qx 'PWDLESS_HOSTNAME=192.0.2.10' <<<"$output"
}

@test "the host name given to the askpass program is lower-cased" {
  add_host demo --host WWW.Example.COM
  run "$PWDLESS" demo true
  run cat "$FAKE_SSH_LOG"
  grep -qx 'PWDLESS_HOSTNAME=www.example.com' <<<"$output"
}

@test "an option after the alias is part of the remote command, never an option for ssh" {
  # So nothing that follows the alias can send the connection, and with it the password, to
  # another host, or switch off the check of the host key.
  add_host demo --host 192.0.2.10
  run "$PWDLESS" demo -o HostName=192.0.2.99 -o StrictHostKeyChecking=no hostname
  [ "$status" -eq 0 ]
  run cat "$FAKE_SSH_LOG"
  grep -qx 'args: -o NumberOfPasswordPrompts=1 -- demo -o HostName=192.0.2.99 -o StrictHostKeyChecking=no hostname' <<<"$output"
}

@test "an unknown alias is refused" {
  run "$PWDLESS" nowhere
  [ "$status" -eq 1 ]
  [[ "$output" == *"no host named 'nowhere'"* ]]
}

@test "refuses to connect through a jump host that would need a password from pwdless" {
  add_host jump --host 192.0.2.10
  add_host demo --host 192.0.2.11
  printf '  ProxyJump jump\n' >>"$HOME/.config/pwdless/hosts/demo.conf"
  run "$PWDLESS" demo hostname
  [ "$status" -eq 1 ]
  [[ "$output" == *"through 'jump'"* ]]
  [[ "$output" == *"Connect to 'jump' first"* ]]
  run grep -F NumberOfPasswordPrompts "$FAKE_SSH_LOG"
  [ "$status" -eq 1 ]
}

@test "a host without a stored password is refused before any connection is attempted" {
  add_host demo --host 192.0.2.10
  drop_password demo
  : >"$FAKE_SSH_LOG"
  run "$PWDLESS" demo
  [ "$status" -eq 1 ]
  [[ "$output" == *"no password stored for 'demo'"* ]]
  run grep -F NumberOfPasswordPrompts "$FAKE_SSH_LOG"
  [ "$status" -eq 1 ]
}

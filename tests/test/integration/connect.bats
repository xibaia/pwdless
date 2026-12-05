#!/usr/bin/env bats
load '../../integration_helpers.bash'

# These tests run the real ssh and the real `security`, against a throw-away HOME and a local SSH
# server. They are the proof that the password really gets from the Keychain through ssh's askpass
# mechanism to the server, with nobody at a terminal.

# Every test gets a fresh HOME, a fresh Keychain and a fresh SSH server, so that tests cannot
# notice each other's hosts or control connections.
setup() {
  start_integration_environment
  detach_stdin
}

teardown() {
  stop_integration_environment
}

@test "a password that does not arrive completely is refused, not stored empty" {
  # The real security command would store an empty password here and report success.
  status=0
  printf '%s\n' "$STUB_PASSWORD" | "$PWDLESS" add demo --host 127.0.0.1 --port "$STUB_PORT" --user alice || status=$?
  [ "$status" -eq 1 ]
  [[ "$output" == *'two identical, non-empty lines'* ]]
  run security find-generic-password -s pwdless/demo
  [ "$status" -eq 44 ]
  [ ! -e "$HOME/.config/pwdless/hosts/demo.conf" ]
}

@test "connects with the password from the Keychain, without anyone at a terminal" {
  run it_add demo
  [ "$status" -eq 0 ]
  run it_connect demo hostname
  [ "$status" -eq 0 ]
  [ "$output" = sshd-stub ]
}

@test "the password goes to ssh and nowhere else" {
  it_add demo >/dev/null
  it_connect demo hostname >/dev/null
  # No regular file in the test HOME holds the password in clear text.
  matches=$(find "$HOME" -type f -exec grep -l -F "$STUB_PASSWORD" {} + 2>/dev/null || true)
  [ -z "$matches" ]
  run cat "$HOME/stub.log"
  [ "$output" = 'password alice ok' ]
}

@test "a wrong password is sent once, not three times" {
  it_add demo >/dev/null
  store_password wrong | "$PWDLESS" passwd demo
  before=$(auth_attempts)
  run it_connect demo hostname
  [ "$status" -ne 0 ]
  [ "$(auth_attempts)" -eq $((before + 1)) ]
}

@test "works with servers that only offer keyboard-interactive authentication" {
  it_add kbd bob >/dev/null
  run it_connect kbd hostname
  [ "$status" -eq 0 ]
  # ssh echoes the name of the server's prompt ("Password") on its own before the command's output.
  [[ "$output" == *sshd-stub ]]
  run cat "$HOME/stub.log"
  [ "$output" = 'keyboard-interactive bob ok' ]
}

@test "an unknown host key is left for a person to confirm" {
  it_add demo >/dev/null
  : >"$HOME/.ssh/known_hosts"
  run it_connect demo hostname
  [ "$status" -ne 0 ]
  [ "$(auth_attempts)" -eq 0 ]
}

@test "the second connection reuses the first, without authenticating again" {
  it_add demo >/dev/null
  it_connect demo hostname >/dev/null
  [ "$(auth_attempts)" -eq 1 ]
  run it_connect demo hostname
  [ "$status" -eq 0 ]
  [ "$(auth_attempts)" -eq 1 ]
  run ssh -O check demo
  [ "$status" -eq 0 ]
}

@test "a jump host never receives the password meant for the destination" {
  it_add jump >/dev/null
  it_add target >/dev/null
  printf '  ProxyJump jump\n' >>"$HOME/.config/pwdless/hosts/target.conf"

  run it_connect target hostname
  [ "$status" -ne 0 ]
  [[ "$output" == *'does not hand out passwords to jump hosts'* ]]
  [ "$(auth_attempts)" -eq 0 ]

  # Once the jump host has a reusable connection, nothing has to log in there any more.
  it_connect jump hostname >/dev/null
  run it_connect target hostname
  [ "$status" -eq 0 ]
  [ "$output" = sshd-stub ]
  run cat "$HOME/stub.log"
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = 'password alice ok' ]
  [ "${lines[1]}" = 'password alice ok' ]
}

@test "list and doctor agree with what is stored and connected" {
  it_add demo >/dev/null
  run "$PWDLESS" doctor
  [ "$status" -eq 0 ]
  run "$PWDLESS" list
  [[ "$output" == *"demo"*"stored"* ]]
  it_connect demo true >/dev/null
  run "$PWDLESS" list
  [[ "$output" == *"demo"*"reusable"* ]]
}

@test "rm removes the password from the Keychain" {
  it_add demo >/dev/null
  run security find-generic-password -s pwdless/demo
  [ "$status" -eq 0 ]
  run "$PWDLESS" rm demo --yes
  [ "$status" -eq 0 ]
  run security find-generic-password -s pwdless/demo
  [ "$status" -eq 44 ]
}

@test "a fresh install can confirm a host key, log in, reuse the connection and uninstall" {
  local prefix="$HOME/bin"
  sh "$PWDLESS_ROOT_DIR/install.sh" --prefix "$prefix"
  local PWDLESS="$prefix/pwdless"
  printf 'Host own\n  HostName 198.51.100.7\n' >"$HOME/.ssh/config"
  cp "$HOME/.ssh/config" "$HOME/ssh-config.original"
  : >"$HOME/.ssh/known_hosts"

  it_add demo
  run it_confirm_host demo hostname
  [ "$status" -eq 0 ]
  [[ "$output" == *'Are you sure you want to continue connecting'* ]]
  [[ "$output" == *sshd-stub* ]]
  [ "$(auth_attempts)" -eq 1 ]
  run it_connect demo hostname
  [ "$status" -eq 0 ]
  [ "$output" = sshd-stub ]
  [ "$(auth_attempts)" -eq 1 ]
  ssh -O exit demo

  run "$PWDLESS" uninstall --yes
  [ "$status" -eq 0 ]
  [ ! -e "$PWDLESS" ]
  [ ! -e "$HOME/.local/share/pwdless" ]
  cmp "$HOME/ssh-config.original" "$HOME/.ssh/config"
  [ -f "$HOME/.config/pwdless/hosts/demo.conf" ]
  run security find-generic-password -s pwdless/demo
  [ "$status" -eq 0 ]
}

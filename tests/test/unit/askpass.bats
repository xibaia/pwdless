#!/usr/bin/env bats
load '../../helpers.bash'

# These tests cover the pwdless code that hands out a password, so every refusal gets its own test.

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
}

PASSWORD_PROMPT="alice@192.0.2.10's password: "

# askpass_env <prompt> VAR=value...: runs pwdless in askpass mode with PWDLESS_* straight from the
# environment, instead of through the helper that poses as ssh. Fills askpass_out, askpass_err and
# askpass_status. Output goes to files rather than through a command substitution: that would start
# a subshell, which changes the parent PID pwdless checks.
askpass_env() {
  local prompt=$1
  shift
  askpass_status=0
  env PWDLESS_ASKPASS=1 "$@" "$PWDLESS" "$prompt" >"$BATS_TEST_TMPDIR/out" 2>"$BATS_TEST_TMPDIR/err" || askpass_status=$?
  askpass_out=$(cat "$BATS_TEST_TMPDIR/out")
  askpass_err=$(cat "$BATS_TEST_TMPDIR/err")
}

assert_refused() {
  [ "$askpass_status" -ne 0 ]
  [ -z "$askpass_out" ]
  [[ "$askpass_err" == pwdless:*refusing* ]]
}

@test "answers a password prompt from the Keychain" {
  add_host demo --host 192.0.2.10
  run askpass_as_ssh "$PASSWORD_PROMPT"
  [ "$status" -eq 0 ]
  [ "$output" = pw-demo ]
}

@test "reads the Keychain without putting the password on a command line" {
  add_host demo --host 192.0.2.10
  askpass_as_ssh "$PASSWORD_PROMPT" >/dev/null
  run tail -n 1 "$FAKE_SECURITY_LOG"
  [ "$output" = 'find-generic-password -s pwdless/demo -w' ]
}

@test "refuses when the asking process is not the one pwdless started" {
  add_host demo --host 192.0.2.10
  askpass_env "$PASSWORD_PROMPT" PWDLESS_PID=1 PWDLESS_SSH=bash PWDLESS_HOST=demo PWDLESS_HOSTNAME=192.0.2.10
  assert_refused
}

@test "refuses when the asking process is not ssh" {
  add_host demo --host 192.0.2.10
  # The parent is this bash process: give it its own PID, but claim it is called ssh.
  askpass_env "$PASSWORD_PROMPT" PWDLESS_PID=$$ PWDLESS_SSH=ssh PWDLESS_HOST=demo PWDLESS_HOSTNAME=192.0.2.10
  assert_refused
  [[ "$askpass_err" == *'is not ssh'* ]]
}

@test "matches the ssh name whatever path ssh was started with" {
  add_host demo --host 192.0.2.10
  # macOS reports the parent as the path it was started with, Linux as the bare name.
  askpass_env "$PASSWORD_PROMPT" PWDLESS_PID=$$ PWDLESS_SSH=/bin/bash PWDLESS_HOST=demo PWDLESS_HOSTNAME=192.0.2.10
  [ "$askpass_status" -eq 0 ]
  [ "$askpass_out" = pw-demo ]
}

@test "refuses when no host was given" {
  add_host demo --host 192.0.2.10
  askpass_env "$PASSWORD_PROMPT" PWDLESS_PID=$$ PWDLESS_SSH=bash
  assert_refused
  [[ "$askpass_err" == *'no host'* ]]
}

@test "refuses when nothing is stored for the host" {
  askpass_env "$PASSWORD_PROMPT" PWDLESS_PID=$$ PWDLESS_SSH=bash PWDLESS_HOST=nowhere PWDLESS_HOSTNAME=192.0.2.10
  [ "$askpass_status" -ne 0 ]
  [ -z "$askpass_out" ]
  [[ "$askpass_err" == pwdless:*'no password stored'* ]]
}

@test "refuses to send the password to a host other than the one pwdless was started for" {
  add_host demo --host 192.0.2.10
  askpass_hostname=203.0.113.99 run askpass_as_ssh "$PASSWORD_PROMPT"
  [ "$status" -ne 0 ]
  [ "$output" != pw-demo ]
  [[ "$output" == *"refusing to send the password for 'demo' to host '192.0.2.10'"* ]]
}

@test "answers prompts that carry no host name, as keyboard-interactive servers send them" {
  add_host demo --host 192.0.2.10
  run askpass_as_ssh '(alice@192.0.2.10) Password: '
  [ "$status" -eq 0 ]
  [ "$output" = pw-demo ]
}

@test "leaves a host key confirmation to a person, and fails when there is nobody to ask" {
  add_host demo --host 192.0.2.10
  prompt="The authenticity of host '192.0.2.10' can't be established. Are you sure you want to continue connecting (yes/no/[fingerprint])? "
  run without_terminal env PWDLESS_HOST=demo PWDLESS_HOSTNAME=192.0.2.10 "$FIXTURES/askpass-from" "$PWDLESS" "$prompt"
  [ "$status" -ne 0 ]
  [ "$output" != *yes* ]
  [ "$output" != pw-demo ]
  [[ "$output" != *'exec '* ]] # it must fail for want of a terminal, not for some other reason
}

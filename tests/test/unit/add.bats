#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
}

config() { printf '%s\n' "$HOME/.ssh/config"; }
host_file() { printf '%s\n' "$HOME/.config/pwdless/hosts/$1.conf"; }

add_without_host() {
  store_password pw | "$PWDLESS" add demo
}

@test "add creates the host file" {
  run add_host demo --host 192.0.2.10 --user alice
  [ "$status" -eq 0 ]
  run cat "$(host_file demo)"
  [ "${lines[0]}" = '# Managed by pwdless. Feel free to edit; pwdless only needs the Host line.' ]
  [ "${lines[1]}" = 'Host demo' ]
  [ "${lines[2]}" = '  HostName 192.0.2.10' ]
  [ "${lines[3]}" = '  User alice' ]
  [ "${lines[4]}" = '  ControlMaster auto' ]
  [ "${lines[5]}" = '  ControlPath ~/.ssh/pwdless-cm-%C' ]
  [ "${lines[6]}" = '  ControlPersist 4h' ]
  [ "${#lines[@]}" -eq 7 ]
}

@test "add stores the password in the Keychain, never on a command line" {
  run add_host demo --host 192.0.2.10
  [ "$status" -eq 0 ]
  run cat "$FAKE_KEYCHAIN"
  [ "$output" = "$(printf 'pwdless/demo\tpw-demo')" ]
  run grep -F -- 'pw-demo' "$FAKE_SECURITY_LOG"
  [ "$status" -eq 1 ]
  run grep -F -- 'add-generic-password -s pwdless/demo' "$FAKE_SECURITY_LOG"
  [ "$status" -eq 0 ]
  [[ "$output" == *' -U -w' ]]
}

@test "add makes ssh read the host files from the first line of ~/.ssh/config" {
  run add_host demo --host 192.0.2.10
  [ "$status" -eq 0 ]
  [ "$(head -n 1 "$(config)")" = "Include $HOME/.config/pwdless/hosts/*.conf" ]
}

@test "the rest of an existing ~/.ssh/config is left untouched, and backed up first" {
  mkdir -p "$HOME/.ssh"
  printf 'Host own\n  HostName 198.51.100.7\n\n' > "$(config)"
  cp "$(config)" "$BATS_TEST_TMPDIR/before"
  run add_host demo --host 192.0.2.10
  [ "$status" -eq 0 ]
  tail -n +2 "$(config)" | diff - "$BATS_TEST_TMPDIR/before"
  cmp "$BATS_TEST_TMPDIR/before" "$HOME/.ssh/config.pwdless-bak"
}

@test "add follows a chain of relative symlinks and preserves the target's permissions" {
  mkdir -p "$HOME/dotfiles" "$HOME/.ssh"
  printf 'Host own\n' > "$HOME/dotfiles/my config"
  chmod 640 "$HOME/dotfiles/my config"
  ln -s 'my config' "$HOME/dotfiles/ssh"
  ln -s ../dotfiles/ssh "$(config)"
  run add_host demo --host 192.0.2.10
  [ "$status" -eq 0 ]
  [ "$(readlink "$(config)")" = ../dotfiles/ssh ]
  [ "$(readlink "$HOME/dotfiles/ssh")" = 'my config' ]
  grep -q '^Include ' "$HOME/dotfiles/my config"
  [ "$(mode_of "$HOME/dotfiles/my config")" = 640 ]
}

@test "a failed config replacement leaves the original intact and can be retried" {
  mkdir -p "$HOME/.ssh"
  printf 'Host own\n  HostName 198.51.100.7\n' > "$(config)"
  cp "$(config)" "$BATS_TEST_TMPDIR/before"
  fail_config_replacement "$(config)"
  run add_host demo --host 192.0.2.10
  [ "$status" -eq 1 ]
  [[ "$output" == *'cannot replace'* ]]
  cmp "$BATS_TEST_TMPDIR/before" "$(config)"
  [ ! -e "$(host_file demo)" ]
  [ ! -s "$FAKE_KEYCHAIN" ]

  unset FAIL_CONFIG_REPLACEMENT
  run add_host demo --host 192.0.2.10
  [ "$status" -eq 0 ]
}

@test "adding a second host does not add the Include line twice" {
  add_host demo --host 192.0.2.10
  run add_host other --host 192.0.2.11
  [ "$status" -eq 0 ]
  [ "$(grep -c '^Include ' "$(config)")" -eq 1 ]
}

@test "the data directory and the host files are private" {
  run add_host demo --host 192.0.2.10
  [ "$(mode_of "$HOME/.ssh")" = 700 ]
  [ "$(mode_of "$HOME/.config/pwdless")" = 700 ]
  [ "$(mode_of "$HOME/.config/pwdless/hosts")" = 700 ]
  [ "$(mode_of "$(host_file demo)")" = 600 ]
}

@test "options can be written as --option=value" {
  run add_host demo --host=192.0.2.10 --user=alice --port=2222 --persist=no
  [ "$status" -eq 0 ]
  run cat "$(host_file demo)"
  [[ "$output" == *'  User alice'* ]]
  [[ "$output" == *'  Port 2222'* ]]
  [[ "$output" != *ControlMaster* ]]
}

@test "an alias must be a safe file name" {
  for bad in '' '../escape' 'has space' 'de/mo' '-flag' '.hidden' 'ünïcode'; do
    run add_host "$bad" --host 192.0.2.10
    [ "$status" -eq 2 ]
  done
}

@test "a host name, port or duration that ssh could misread is refused" {
  run add_host demo --host '192.0.2.10
ProxyCommand evil'
  [ "$status" -eq 1 ]
  run add_host demo --host 192.0.2.10 --port 22a
  [ "$status" -eq 1 ]
  run add_host demo --host 192.0.2.10 --persist forever
  [ "$status" -eq 1 ]
  run add_host demo --host 192.0.2.10 --user 'alice -oProxyCommand=evil'
  [ "$status" -eq 1 ]
  [ ! -e "$(host_file demo)" ]
}

@test "an alias that exists, or that the user's ssh config already uses, is refused" {
  add_host demo --host 192.0.2.10
  run add_host demo --host 192.0.2.10
  [ "$status" -eq 1 ]
  [[ "$output" == *"'demo' already exists"* ]]

  mkdir -p "$HOME/.ssh"
  printf 'Host taken\n  HostName 203.0.113.9\n' > "$(config)"
  run add_host taken --host 192.0.2.10
  [ "$status" -eq 1 ]
  [[ "$output" == *"'taken' is already used"* ]]
  [ ! -e "$(host_file taken)" ]
}

@test "without a terminal, --host is required" {
  run add_without_host
  [ "$status" -eq 2 ]
  [[ "$output" == *'--host is required'* ]]
}

# The real security command stores an empty password, and reports success, whenever its two lines
# of input are missing, empty or different. pwdless has to be the one that refuses.
@test "without a terminal, a password that is not given as two identical lines is refused" {
  first_status=0 second_status=0 third_status=0 fourth_status=0
  printf 'pw\n' | "$PWDLESS" add demo --host 192.0.2.10 || first_status=$?
  printf 'one\ntwo\n' | "$PWDLESS" add demo --host 192.0.2.10 || second_status=$?
  printf '\n\n' | "$PWDLESS" add demo --host 192.0.2.10 || third_status=$?
  "$PWDLESS" add demo --host 192.0.2.10 </dev/null || fourth_status=$?
  for status in "$first_status" "$second_status" "$third_status" "$fourth_status"; do
    [ "$status" -eq 1 ]
  done
  [ ! -e "$(host_file demo)" ]
  [ ! -s "$FAKE_KEYCHAIN" ]
}

@test "a password made of spaces is still a password" {
  printf '  \n  \n' | "$PWDLESS" add demo --host 192.0.2.10
  run cat "$FAKE_KEYCHAIN"
  [ "$output" = "$(printf 'pwdless/demo\t  ')" ]
}

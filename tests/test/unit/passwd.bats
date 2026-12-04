#!/usr/bin/env bats
load '../../helpers.bash'

setup() {
  fresh_home
  use_fake_security
  use_fake_ssh
  detach_stdin
}

# passwd_with <password> <alias>: feeds a new password to `pwdless passwd`.
passwd_with() {
  store_password "$1" | "$PWDLESS" passwd "$2"
}

@test "passwd stores the new password in place of the old one" {
  add_host demo --host 192.0.2.10
  passwd_with new-secret demo
  run cat "$FAKE_KEYCHAIN"
  [ "$output" = "$(printf 'pwdless/demo\tnew-secret')" ]
  run grep -F -- 'new-secret' "$FAKE_SECURITY_LOG"
  [ "$status" -eq 1 ]
}

@test "the password is replaced also after the login user was changed in the host file" {
  # The Keychain item is found by the alias alone. Were it tied to the login user as well, the new
  # password would go in beside the old one, and the old one would keep being found.
  add_host demo --host 192.0.2.10 --user alice
  sed -i '' 's/^  User .*/  User bob/' "$HOME/.config/pwdless/hosts/demo.conf"
  passwd_with new-secret demo
  run grep -F -- 'add-generic-password -s pwdless/demo -a demo -l pwdless: demo -U -w' "$FAKE_SECURITY_LOG"
  [ "$status" -eq 0 ]
  run cat "$FAKE_KEYCHAIN"
  [ "$output" = "$(printf 'pwdless/demo\tnew-secret')" ]
}

@test "passwd refuses an unknown host" {
  run passwd_with pw nowhere
  [ "$status" -eq 1 ]
  [[ "$output" == *"no host named 'nowhere'"* ]]
}

@test "without a terminal, passwd refuses anything but two identical lines, and keeps the old password" {
  add_host demo --host 192.0.2.10
  status=0
  printf 'new\n' | "$PWDLESS" passwd demo || status=$?
  [ "$status" -eq 1 ]
  run cat "$FAKE_KEYCHAIN"
  [ "$output" = "$(printf 'pwdless/demo\tpw-demo')" ]
}

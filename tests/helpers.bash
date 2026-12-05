# Shared by the unit tests. Everything runs against a throw-away HOME, and `security` is swapped
# for a fake, so no unit test ever touches a real Keychain, ssh config or network.
PWDLESS_ROOT_DIR=${BATS_TEST_DIRNAME%/tests/test/*}
export PWDLESS="$PWDLESS_ROOT_DIR/bin/pwdless"
FIXTURES="$PWDLESS_ROOT_DIR/tests/fixtures"

# fresh_home: gives the test an empty HOME, so pwdless writes only inside the test directory.
fresh_home() {
  HOME="$BATS_TEST_TMPDIR/home"
  export HOME
  mkdir -p "$HOME"
}

# use_fake_security: replaces `security` with one that keeps items in a file.
use_fake_security() {
  PATH="$FIXTURES/security:$PATH"
  export PATH
  FAKE_KEYCHAIN="$BATS_TEST_TMPDIR/keychain"
  FAKE_SECURITY_LOG="$BATS_TEST_TMPDIR/security.log"
  export FAKE_KEYCHAIN FAKE_SECURITY_LOG
  : >"$FAKE_KEYCHAIN"
  : >"$FAKE_SECURITY_LOG"
}

# use_fake_ssh: replaces `ssh` with one that only answers `-G` and records the rest.
use_fake_ssh() {
  PATH="$FIXTURES/ssh:$PATH"
  export PATH
  FAKE_SSH_LOG="$BATS_TEST_TMPDIR/ssh.log"
  export FAKE_SSH_LOG
  : >"$FAKE_SSH_LOG"
}

# Refuse only the final rename of the SSH config, after the candidate is complete.
fail_config_replacement() {
  local fixture_bin=$BATS_TEST_TMPDIR/failing-mv
  mkdir -p "$fixture_bin"
  cat >"$fixture_bin/mv" <<'SH'
#!/bin/sh
destination=
for destination do
  :
done
[ "$destination" != "$FAIL_CONFIG_REPLACEMENT" ] || exit 1
exec /bin/mv "$@"
SH
  chmod +x "$fixture_bin/mv"
  PATH="$fixture_bin:$PATH"
  export PATH
  export FAIL_CONFIG_REPLACEMENT="$1"
}

# store_password <password>: feeds a password to `pwdless add` / `pwdless passwd` the way a script would.
store_password() {
  printf '%s\n%s\n' "$1" "$1"
}

# add_host <alias> [options]: adds a host with the fake Keychain in place.
add_host() {
  local alias=$1
  shift
  store_password "pw-$alias" | "$PWDLESS" add "$alias" "$@"
}

# askpass_as_ssh <prompt>: runs pwdless in askpass mode from a parent that passes for the ssh process.
askpass_as_ssh() {
  PWDLESS_HOST=${askpass_host:-demo} PWDLESS_HOSTNAME=${askpass_hostname:-192.0.2.10} \
    "$FIXTURES/askpass-from" "$PWDLESS" "$1"
}

# without_terminal <command...>: runs an external command with no controlling terminal, the way an
# agent's commands run. The command is started in a forked child, because a process group leader
# cannot call setsid.
without_terminal() {
  perl -MPOSIX -e '
    my $pid = fork();
    die "fork: $!" unless defined $pid;
    if ($pid == 0) {
      POSIX::setsid();
      exec @ARGV or die "exec @ARGV: $!";
    }
    waitpid($pid, 0);
    exit($? >> 8);
  ' -- "$@"
}

# detach_stdin: makes standard input something other than a terminal, also when the tests are run
# from an interactive shell, so pwdless takes the no-terminal paths that scripts and agents take.
detach_stdin() {
  exec </dev/null
}

# drop_password <alias>: removes the host's item from the fake Keychain.
drop_password() {
  grep -v "pwdless/$1"$'\t' "$FAKE_KEYCHAIN" >"$FAKE_KEYCHAIN.tmp" || true
  mv "$FAKE_KEYCHAIN.tmp" "$FAKE_KEYCHAIN"
}

# mode_of <path>: the permission bits of a file, on macOS and Linux alike.
mode_of() {
  stat -f %Lp "$1" 2>/dev/null || stat -c %a "$1"
}

# Setup for the integration tests: a throw-away HOME with a Keychain of its own, and a local SSH
# server. The tests then go through the real ssh and the real `security`; only the server is fake.
PWDLESS_ROOT_DIR=${BATS_TEST_DIRNAME%/tests/test/*}
load "$PWDLESS_ROOT_DIR/tests/helpers.bash"

STUB_PASSWORD=s3cret
STUB_HOSTS='demo kbd jump target'

start_integration_environment() {
  # A short path: a control socket's path has to stay under 104 bytes on macOS.
  export HOME
  HOME=$(mktemp -d /tmp/pwdless-it.XXXXXX)

  # OpenSSH does not look at $HOME, but the security command does: with this HOME the Keychain
  # calls of the tests cannot reach the Keychain of the user running them.
  local keychain=$HOME/Library/Keychains/login.keychain-db
  mkdir -p "$HOME/.ssh" "$HOME/Library/Keychains"
  security create-keychain -p keychain-password "$keychain"
  security list-keychains -d user -s "$keychain"
  security default-keychain -d user -s "$keychain"
  security unlock-keychain -p keychain-password "$keychain" </dev/null
  security set-keychain-settings "$keychain"

  # From here on, ssh is the wrapper that pins the real ssh to this HOME.
  PATH="$FIXTURES/sshd:$PATH"
  export PATH

  : >"$HOME/stub.log"
  "${PWDLESS_TEST_PYTHON:?the Makefile sets this}" "$PWDLESS_ROOT_DIR/tests/sshd_stub.py" \
    --port 0 --port-file "$HOME/stub.port" --user alice --password "$STUB_PASSWORD" \
    --keyboard-interactive-user bob --log "$HOME/stub.log" >"$HOME/stub.out" 2>&1 &
  STUB_PID=$!
  for _ in $(seq 100); do
    [ -s "$HOME/stub.port" ] && break
    sleep 0.1
  done
  [ -s "$HOME/stub.port" ] || { echo "the SSH server of the tests did not start" >&2; return 1; }
  STUB_PORT=$(cat "$HOME/stub.port")

  # Trust the server's host key up front. Trusting a host is a person's decision, and these tests
  # run without a terminal, so there is nobody to make it.
  ssh-keyscan -t ecdsa -T 5 -p "$STUB_PORT" 127.0.0.1 2>/dev/null >"$HOME/.ssh/known_hosts" || true
  cp "$HOME/.ssh/known_hosts" "$HOME/known_hosts.trusted"
}

stop_integration_environment() {
  local host
  for host in $STUB_HOSTS; do ssh -O exit "$host" >/dev/null 2>&1 || true; done
  kill "$STUB_PID" 2>/dev/null || true
  wait "$STUB_PID" 2>/dev/null || true
  rm -rf "$HOME"
}

# it_add <alias> [user]: adds the test server as a host. alice logs in with a password, bob has
# to go through keyboard-interactive.
#
# Besides adding the host, this points the host's own ssh options at the test HOME. The wrapper
# script that is ssh on PATH cannot cover the ssh that ssh itself starts for a ProxyJump: that one
# runs the real ssh binary with the host's configuration file, and would otherwise use the real
# ~/.ssh of whoever runs the tests.
it_add() {
  local alias=$1 conf
  store_password "$STUB_PASSWORD" | "$PWDLESS" add "$alias" --host 127.0.0.1 --port "$STUB_PORT" --user "${2:-alice}"
  conf=$HOME/.config/pwdless/hosts/$alias.conf
  perl -pi -e "s|^  ControlPath .*|  ControlPath $HOME/.ssh/cm-%C|; s|^  ControlPersist .*|  ControlPersist 5s|" "$conf"
  printf '  UserKnownHostsFile %s\n  GlobalKnownHostsFile /dev/null\n  PubkeyAuthentication no\n' \
    "$HOME/.ssh/known_hosts" >>"$conf"
}

# it_connect: runs pwdless the way an agent would, with no controlling terminal at all.
it_connect() {
  without_terminal "$PWDLESS" "$@"
}

# auth_attempts: how many passwords the test server has seen so far.
auth_attempts() {
  grep -c . "$HOME/stub.log" || true
}

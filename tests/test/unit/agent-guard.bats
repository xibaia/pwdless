#!/usr/bin/env bats
load '../../helpers.bash'

# The guard is a hook: it reads the tool call from standard input and refuses with exit code 2.
# It is given a HOME with two pwdless hosts, demo and build.

GUARD=$PWDLESS_ROOT_DIR/contrib/agent-guard.sh

setup() {
  fresh_home
  mkdir -p "$HOME/.config/pwdless/hosts"
  printf 'Host demo\n  HostName 192.0.2.10\n' >"$HOME/.config/pwdless/hosts/demo.conf"
  printf 'Host build\n  HostName 192.0.2.11\n' >"$HOME/.config/pwdless/hosts/build.conf"
}

# guard <command>: the JSON a tool hands to the hook for a shell command. A line break in the
# command arrives as the two characters \n, and a double quote as \".
guard() {
  printf '{"tool_name":"Bash","tool_input":{"command":"%s","description":"run a command"},"cwd":"/x"}' "$1" |
    "$GUARD"
}

refuses() {
  run guard "$1"
  [ "$status" -eq 2 ]
}

allows() {
  run guard "$1"
  [ "$status" -eq 0 ]
}

# exit_of <guard> <json>: the exit code of the guard for a tool call given as it is.
exit_of() {
  local status=0
  printf '%s' "$2" | "$1" 2>/dev/null || status=$?
  printf '%s\n' "$status"
}

@test "refuses anything that runs security, wherever it is in the command" {
  refuses 'security find-generic-password -s pwdless/demo -w'
  refuses 'security dump-keychain -d'
  refuses 'security find-generic-password -g'
  refuses 'echo ok && sudo security add-generic-password -s pwdless/demo -w'
  refuses 'cd /tmp\nsecurity find-generic-password -w'
  refuses 'cat notes | /usr/bin/security find-generic-password -w'
  refuses 'env X=1 security list-keychains'
  run guard 'security version'
  [[ "$output" == *"'security' reads passwords out of the Keychain"* ]]
}

@test "leaves commands alone that merely mention security" {
  allows 'grep -rn security lib/'
  allows 'git commit -m \"security: tighten the host check\"'
  allows 'cd security && make test'
  allows 'cat security-notes.txt'
  allows 'brew install security-tool'
}

@test "refuses connecting to a host that pwdless manages" {
  refuses 'pwdless demo'
  refuses 'ssh demo hostname'
  refuses 'ssh -t demo'
  refuses 'scp notes.txt demo:/tmp/'
  refuses 'rsync -a src/ build:/srv/'
  refuses '/opt/homebrew/bin/pwdless build'
  refuses 'cd /app && ssh build make deploy'
  refuses 'echo yes | pwdless demo'
}

@test "says which host it refused and where to allow it" {
  run guard 'pwdless demo hostname'
  [ "$status" -eq 2 ]
  [[ "$output" == *"connecting to 'demo' is not for agents"* ]]
  [[ "$output" == *"ALLOWED_HOSTS in $GUARD"* ]]
}

@test "allows the other pwdless commands, and other hosts" {
  allows 'pwdless list'
  allows 'pwdless doctor'
  allows 'pwdless add demo --host 192.0.2.10 --user alice'
  allows 'pwdless passwd demo'
  allows 'pwdless rm demo'
  allows 'pwdless --version'
  allows 'ssh github.com'
  allows 'ssh own-server'
  allows 'ssh-keygen -t ed25519'
  allows 'cat ~/.config/pwdless/hosts/demo.conf'
}

@test "allows the hosts in ALLOWED_HOSTS, and only those" {
  # The guard with one host allowed.
  sed 's/^ALLOWED_HOSTS=""/ALLOWED_HOSTS="demo"/' "$GUARD" >"$BATS_TEST_TMPDIR/guard"
  chmod +x "$BATS_TEST_TMPDIR/guard"
  [ "$(exit_of "$BATS_TEST_TMPDIR/guard" '{"tool_input":{"command":"pwdless demo hostname"}}')" = 0 ]
  [ "$(exit_of "$BATS_TEST_TMPDIR/guard" '{"tool_input":{"command":"ssh build hostname"}}')" = 2 ]
}

@test "a command that follows a line break is a command" {
  refuses 'echo a\nsecurity version'
  refuses 'echo a\npwdless demo'
}

@test "does not depend on how the tool lays out its JSON" {
  [ "$(exit_of "$GUARD" '{"tool_input": { "command": "pwdless demo hostname" } }')" = 2 ]
  [ "$(exit_of "$GUARD" '{
    "tool_name": "Bash",
    "tool_input": {
      "command": "ssh demo",
      "description": "deploy to demo"
    }
  }')" = 2 ]
}

@test "a host name in the description is not a connection" {
  # Tools have the model write a description of each command. It may well mention a host.
  [ "$(exit_of "$GUARD" '{"tool_input":{"command":"rsync -a src/ other-server:/srv/","description":"copy the demo build over"}}')" = 0 ]
}

@test "a host name in quotes is a connection all the same" {
  refuses 'pwdless \"demo\" hostname'
  refuses 'ssh build \"uname -a\"'
}

@test "falls back to the whole tool call when the command is not where it is expected" {
  [ "$(exit_of "$GUARD" '{"tool_input":{"cmd":"pwdless demo hostname"}}')" = 2 ]
}

@test "with no tool call on standard input there is nothing to refuse" {
  run "$GUARD" </dev/null
  [ "$status" -eq 0 ]
}

@test "when pwdless manages no host, only security is refused" {
  rm "$HOME/.config/pwdless/hosts/demo.conf" "$HOME/.config/pwdless/hosts/build.conf"
  allows 'ssh demo'
  allows 'pwdless demo'
  allows 'ssh anywhere'
  refuses 'security version'
}

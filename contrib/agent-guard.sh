#!/bin/bash
# pwdless-agent-guard: a hook for AI coding tools that refuses two kinds of shell command.
#
#   1. `security ...`, which reads passwords out of the Keychain and into the model's context
#   2. a connection to a host that pwdless manages, unless the host is in ALLOWED_HOSTS below
#
# The tool runs it before each shell command (a "PreToolUse" hook) and hands over the tool call
# as JSON on standard input. Exit code 2 refuses the command. Setup for Claude Code and ZCode is
# in docs/agent-guard.md.
#
# This is a fence, not a wall. It stops the routine mistake: an agent that reaches for
# `security ... -w` to "check" a password, or connects to a production host on its own. It does
# not stop an agent that sets out to get around it, and nothing can, short of another macOS
# user: any program of yours can read your Keychain.

# Hosts the agent may connect to, separated by spaces. It gets no password either way, but on
# these hosts it can do anything you can.
ALLOWED_HOSTS=""

hosts_dir=$HOME/.config/pwdless/hosts

# Byte for byte: the patterns are ASCII, and the regex code of bash 3.2 is not at its best with
# multibyte text.
export LC_ALL=C

refuse() {
  printf 'pwdless-agent-guard: %s\n' "$1" >&2
  exit 2
}

call=$(cat)
[ -n "$call" ] || exit 0

# The command is the JSON string that follows "command":. If a tool calls it something else, the
# whole tool call is scanned instead: that works too, except that a host name in a description
# then counts as well.
command=$(printf '%s' "$call" | perl -0777 -ne 'print $1 if /"command": *"((?:[^"\\]|\\.)*)/s')
if [ -n "$command" ]; then
  call=$command
else
  call=$(printf '%s' "$call" | sed 's/": *"/; /g')
fi
# Quotes arrive as \" and a line break as \n. A line break is a command separator, as in a shell.
call=$(printf '%s' "$call" | sed -e 's/\\"/"/g' -e 's/\\\\/\\/g' -e 's/\\n/; /g')

# Where a command starts: at the beginning, after ; & | ( or `, or after sudo, env, xargs, exec
# or command and whatever options they take. A command may be given with a path, as in /usr/bin/ssh.
start='(^|[;&|(`])[[:space:]]*(sudo[[:space:]]+(-[^[:space:]]+[[:space:]]+)*|env[[:space:]]+([A-Za-z_][A-Za-z_0-9]*=[^[:space:]]*[[:space:]]+)*|xargs[[:space:]]+(-[^[:space:]]+[[:space:]]+)*|(exec|command)[[:space:]]+)*([^[:space:]]*/)?'

re="${start}"'security([[:space:]]|$)'
if [[ $call =~ $re ]]; then
  refuse "'security' reads passwords out of the Keychain and into this conversation. Ask the user to run it."
fi

# The hosts pwdless manages: the Host lines of its host files.
managed=
for file in "$hosts_dir"/*.conf; do
  [ -e "$file" ] || continue
  managed=$managed' '$(awk '$1 == "Host" { for (i = 2; i <= NF; i++) print $i }' "$file")
done
# A Host pattern such as *.example.com must not be expanded against the current directory.
set -f

for host in $managed; do
  allowed=
  for name in $ALLOWED_HOSTS; do [ "$name" != "$host" ] || allowed=1; done
  [ -z "$allowed" ] || continue

  message="connecting to '$host' is not for agents. Ask the user, or add '$host' to ALLOWED_HOSTS in $0."
  # `pwdless <host>` is the short form of a connection, in quotes or not. ssh, scp, sftp and rsync
  # reach an pwdless host without pwdless once a connection to it is reusable.
  re="${start}"'pwdless[[:space:]]+'
  re="$re""[\"']?${host}[\"']?([^A-Za-z0-9._-]|$)"
  if [[ $call =~ $re ]]; then refuse "$message"; fi
  re="${start}"'(ssh|scp|sftp|rsync)[[:space:]]'
  edge="(^|[^A-Za-z0-9._-])${host}([^A-Za-z0-9._-]|$)"
  if [[ $call =~ $re ]] && [[ $call =~ $edge ]]; then refuse "$message"; fi
done

exit 0

# shellcheck shell=sh disable=SC3043
# Loaded by bin/pwdless when ssh runs it as the SSH_ASKPASS program, which cmd_connect arranges by
# setting SSH_ASKPASS=pwdless and SSH_ASKPASS_REQUIRE=force. ssh starts it with the prompt as the only
# argument, reads the answer from standard output, and passes the following in the environment:
#   PWDLESS_HOST      alias the connection was started for
#   PWDLESS_HOSTNAME  lower-cased HostName of that alias
#   PWDLESS_PID       PID of the ssh process: pwdless exec's into ssh, so ssh kept pwdless's PID
#   PWDLESS_SSH       path of the ssh binary

askpass_refuse() {
  printf 'pwdless: %s\n' "$*" >&2
  exit 1
}

# askpass_human <prompt>: puts every other question (an unknown host key, a verification code, a
# key passphrase) to the person at the terminal. With no terminal there is nobody to ask: fail.
askpass_human() {
  local answer
  printf '%s' "$1" > /dev/tty 2> /dev/null || exit 1
  case $1 in
    *assphrase*)
      stty -echo < /dev/tty 2> /dev/null || true
      trap 'stty echo </dev/tty 2>/dev/null' EXIT
      ;;
  esac
  IFS= read -r answer < /dev/tty || exit 1
  stty echo < /dev/tty 2> /dev/null || true
  trap - EXIT
  printf '%s\n' "$answer"
}

# Prints the host name in prompts of the form "user@host's password: "; nothing for other formats.
askpass_host() {
  local rest
  case $1 in
    *"'s password"*) ;;
    *) return 0 ;;
  esac
  rest=${1#*@}
  lower "${rest%%\'*}"
}

askpass_main() {
  local prompt="$1" parent='' host=''

  # Only the ssh process that pwdless started gets an answer. Anything else that runs this script
  # with PWDLESS_ASKPASS=1, another tool or a stray script, gets nothing.
  if [ -z "${PWDLESS_PID:-}" ] || [ "$PWDLESS_PID" != "$PPID" ]; then
    askpass_refuse "refusing to answer: I was not started by the ssh process that pwdless launched"
  fi
  # Compare names, not paths: macOS reports the parent as the path it was started with
  # (/usr/bin/ssh), Linux as the bare name (ssh).
  parent=$(ps -o comm= -p "$PPID" 2> /dev/null) || parent=
  if [ -z "${PWDLESS_SSH:-}" ] || [ "${parent##*/}" != "${PWDLESS_SSH##*/}" ]; then
    askpass_refuse "refusing to answer: the process asking is not ssh"
  fi
  if [ -z "${PWDLESS_HOST:-}" ]; then
    askpass_refuse "refusing to answer: no host was given"
  fi

  # Passwords only. Anything else needs a person.
  case $prompt in
    *[Pp]assword*) ;;
    *)
      askpass_human "$prompt"
      return 0
      ;;
  esac

  # Never hand a password to a host other than the one pwdless was told to connect to. A jump host
  # in a ProxyJump setting asks through the same prompt.
  host=$(askpass_host "$prompt")
  if [ -n "$host" ] && [ "$host" != "${PWDLESS_HOSTNAME:-}" ]; then
    askpass_refuse "refusing to send the password for '$PWDLESS_HOST' to host '$host'"
  fi

  security find-generic-password -s "pwdless/$PWDLESS_HOST" -w 2> /dev/null ||
    askpass_refuse "no password stored for '$PWDLESS_HOST' (fix with: pwdless passwd $PWDLESS_HOST)"
}

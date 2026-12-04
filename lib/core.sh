# shellcheck shell=sh disable=SC3043
# Shared helpers for bin/pwdless and its subcommands. Only defines names; does nothing when sourced.

PWDLESS_DATA_DIR=$HOME/.config/pwdless
PWDLESS_HOSTS_DIR=$PWDLESS_DATA_DIR/hosts
PWDLESS_SSH_DIR=$HOME/.ssh
PWDLESS_SSH_CONFIG=$PWDLESS_SSH_DIR/config
# This goes in as the first line of ~/.ssh/config. ssh uses the first value it meets for each
# keyword, so nothing later in the user's own file can override a host that pwdless defines.
PWDLESS_INCLUDE_LINE="Include $PWDLESS_HOSTS_DIR/*.conf"
# A literal for ssh's configuration: ssh expands the tilde itself.
# shellcheck disable=SC2034,SC2088
PWDLESS_CONTROL_PATH='~/.ssh/pwdless-cm-%C'
PWDLESS_SSH_BIN=$(command -v ssh 2> /dev/null || true)
# shellcheck disable=SC2034
PWDLESS_CURRENT_USER=${USER:-$(id -un)}

die() {
  printf 'pwdless: %s\n' "$*" >&2
  exit 1
}

usage_error() {
  printf 'pwdless: %s\n' "$*" >&2
  printf "Run 'pwdless help' for usage.\n" >&2
  exit 2
}

warn() {
  printf 'pwdless: %s\n' "$*" >&2
}

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

require_tools() {
  [ "$(uname -s)" = Darwin ] || die "pwdless keeps passwords in the macOS Keychain, which $(uname -s) does not have"
  command -v security > /dev/null 2>&1 || die "the security command was not found"
  [ -n "$PWDLESS_SSH_BIN" ] || die "ssh was not found in PATH"
}

# matches_ascii <string> <ERE>: true when the string is a single line of ASCII characters that
# matches the pattern as a whole. The check runs in the C locale on purpose: under a UTF-8 locale
# the shell's own pattern matching lets letters such as "é" pass as [a-zA-Z].
matches_ascii() {
  local lines
  lines=$(printf '%s\n' "$1" | LC_ALL=C grep -c '^') || true
  [ "$lines" = 1 ] && printf '%s\n' "$1" | LC_ALL=C grep -qsE "^$2\$"
}

# validate_alias <name>: letters, digits, dot, underscore and hyphen, starting with a letter or
# digit. That keeps the name safe as a file name and as an ssh Host pattern.
validate_alias() {
  matches_ascii "$1" '[a-zA-Z0-9][a-zA-Z0-9._-]*'
}

host_file() {
  printf '%s/%s.conf\n' "$PWDLESS_HOSTS_DIR" "$1"
}

host_exists() {
  [ -f "$(host_file "$1")" ]
}

# Prints the configured aliases, one per line; prints nothing when there are none.
hosts_all() {
  local file
  [ -d "$PWDLESS_HOSTS_DIR" ] || return 0
  for file in "$PWDLESS_HOSTS_DIR"/*.conf; do
    [ -e "$file" ] || continue
    file=${file##*/}
    printf '%s\n' "${file%.conf}"
  done
}

# host_field <alias> <Keyword>: the first value of that keyword in the host file.
host_field() {
  awk -v keyword="$2" '$1 == keyword { print $2; exit }' "$(host_file "$1")"
}

# ssh_conf <alias> <keyword>: the value ssh really uses for the host (it reads `ssh -G`, which
# does not connect anywhere).
ssh_conf() {
  "$PWDLESS_SSH_BIN" -G "$1" 2> /dev/null | awk -v keyword="$2" '$1 == keyword { print $2; exit }'
}

ssh_version() {
  local version
  version=$("$PWDLESS_SSH_BIN" -V 2>&1)
  version=${version#OpenSSH_}
  printf '%s\n' "${version%%[p,]*}"
}

# SSH_ASKPASS_REQUIRE, which pwdless relies on, exists since OpenSSH 8.4.
ssh_supports_askpass_require() {
  ssh_version | awk '{ split($1, v, "."); exit !(v[1] > 8 || (v[1] == 8 && v[2] >= 4)) }'
}

keychain_service() {
  printf 'pwdless/%s\n' "$1"
}

# Finds out whether a password is stored. Never decrypts it.
keychain_has() {
  security find-generic-password -s "$(keychain_service "$1")" > /dev/null 2>&1
}

keychain_delete() {
  security delete-generic-password -s "$(keychain_service "$1")" > /dev/null 2>&1
}

# keychain_set <alias>: stores a password typed by the user.
#
# The account name of the Keychain item is the alias, like its service. So the item is found by
# the alias alone, and -U replaces the old password whatever else was changed in the host file.
#
# On a terminal, `security` asks for the password itself, twice, and pwdless never sees it. Without a
# terminal, `security` reads two lines from standard input, but stores an empty password and
# reports success whenever those lines are missing, empty or different. So pwdless reads the lines
# itself in that case, checks them, and passes them on: the password stays in memory, and off
# every command line.
keychain_set() {
  local service label first='' second=''
  service=$(keychain_service "$1")
  label="pwdless: $1"
  if [ -t 0 ]; then
    security add-generic-password -s "$service" -a "$1" -l "$label" -U -w
    return
  fi
  IFS= read -r first || :
  IFS= read -r second || :
  if [ -z "$first" ] || [ "$first" != "$second" ]; then
    die "without a terminal, the password has to arrive on standard input as two identical, non-empty lines"
  fi
  printf '%s\n%s\n' "$first" "$second" | security add-generic-password -s "$service" -a "$1" -l "$label" -U -w
}

# Makes sure ssh reads pwdless's host files. The user's config is touched by adding or removing that
# one line only. It is written through a symlink when it is one, as dotfile managers set that up;
# renaming a new file over it would break such a link.
ensure_include() {
  local tmp
  if [ ! -d "$PWDLESS_SSH_DIR" ]; then
    # ssh makes ~/.ssh private when it creates it. So does pwdless.
    mkdir -p "$PWDLESS_SSH_DIR" || die "cannot create $PWDLESS_SSH_DIR"
    chmod 700 "$PWDLESS_SSH_DIR"
  fi
  if [ -f "$PWDLESS_SSH_CONFIG" ] && grep -qsxF "$PWDLESS_INCLUDE_LINE" "$PWDLESS_SSH_CONFIG"; then
    return 0
  fi
  if [ -e "$PWDLESS_SSH_CONFIG" ]; then
    cp -p "$PWDLESS_SSH_CONFIG" "$PWDLESS_SSH_CONFIG.pwdless-bak" || die "cannot back up $PWDLESS_SSH_CONFIG"
  fi
  tmp=$(mktemp) || die "cannot create a temporary file"
  {
    printf '%s\n' "$PWDLESS_INCLUDE_LINE"
    if [ -e "$PWDLESS_SSH_CONFIG" ]; then cat "$PWDLESS_SSH_CONFIG"; fi
  } > "$tmp" || die "cannot prepare $PWDLESS_SSH_CONFIG"
  cat "$tmp" > "$PWDLESS_SSH_CONFIG"
  rm -f "$tmp"
  chmod 600 "$PWDLESS_SSH_CONFIG"
}

remove_include() {
  local tmp
  [ -f "$PWDLESS_SSH_CONFIG" ] || return 0
  grep -qsxF "$PWDLESS_INCLUDE_LINE" "$PWDLESS_SSH_CONFIG" || return 0
  tmp=$(mktemp) || die "cannot create a temporary file"
  grep -vxF "$PWDLESS_INCLUDE_LINE" "$PWDLESS_SSH_CONFIG" > "$tmp" || true
  cat "$tmp" > "$PWDLESS_SSH_CONFIG"
  rm -f "$tmp"
}

# confirm <question>: asks on the terminal. Fails when there is no terminal to ask in.
confirm() {
  local answer
  [ -t 0 ] || die "there is no terminal to ask in; re-run with --yes"
  printf '%s [y/N] ' "$1"
  IFS= read -r answer || return 1
  case $answer in
    [yY] | [yY][eE][sS]) return 0 ;;
  esac
  return 1
}

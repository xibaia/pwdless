# shellcheck shell=sh disable=SC3043
# `pwdless rm <alias>`: removes a host and its stored password.

cmd_rm() {
  local alias='' assume_yes=''

  while [ $# -gt 0 ]; do
    case $1 in
      --yes | -y)
        assume_yes=1
        shift
        ;;
      -*) usage_error "unknown option: $1" ;;
      *)
        [ -z "$alias" ] || usage_error "unexpected argument: $1"
        alias=$1
        shift
        ;;
    esac
  done

  require_tools
  host_exists "$alias" || die "no host named '$alias' (see: pwdless list)"

  if [ -z "$assume_yes" ]; then
    if ! confirm "Remove '$alias' and its stored password?"; then
      printf 'Aborted.\n'
      return 1
    fi
  fi

  # Close a reusable connection first; it would keep working without the host definition.
  "$PWDLESS_SSH_BIN" -O exit "$alias" > /dev/null 2>&1 || true
  rm -f "$(host_file "$alias")"
  keychain_delete "$alias" || true
  printf "Removed '%s'.\n" "$alias"
}

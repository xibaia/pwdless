# shellcheck shell=sh disable=SC3043
# `pwdless passwd <alias>`: stores a new password for a host.

cmd_passwd() {
  local alias=''

  while [ $# -gt 0 ]; do
    case $1 in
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

  keychain_set "$alias"
  printf 'Password updated for %s.\n' "$alias"
}

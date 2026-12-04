# shellcheck shell=sh disable=SC3043
# `pwdless <alias>`: replaces itself with ssh, having set pwdless up as ssh's askpass program.

# The password of a host only ever goes to the ssh process that pwdless starts. A jump host is
# reached by a second ssh that the first one starts along the way, and that one gets nothing from
# pwdless. So a jump host managed by pwdless needs a reusable connection already open, or a key.
# Checking up front spares the user an opaque "Connection closed by UNKNOWN port 65535".
require_usable_jump_hosts() {
  local jumps jump
  jumps=$(printf '%s' "$(ssh_conf "$1" proxyjump)" | tr ',' ' ')
  for jump in $jumps; do
    if host_exists "$jump" && ! "$PWDLESS_SSH_BIN" -O check "$jump" > /dev/null 2>&1; then
      die "cannot connect to '$1' through '$jump': pwdless does not hand out passwords to jump hosts.
Connect to '$jump' first and retry while that connection is reusable, or give '$jump' a key."
    fi
  done
}

cmd_connect() {
  local alias="$1" hostname
  shift
  require_tools
  host_exists "$alias" || die "no host named '$alias' (see: pwdless list)"
  keychain_has "$alias" || die "no password stored for '$alias' (fix with: pwdless passwd $alias)"
  require_usable_jump_hosts "$alias"
  hostname=$(lower "$(ssh_conf "$alias" hostname)")

  # NumberOfPasswordPrompts=1: a wrong password is sent once, not three times, which keeps
  # servers with fail2ban from banning this machine.
  PWDLESS_ASKPASS=1 \
    PWDLESS_HOST=$alias \
    PWDLESS_HOSTNAME=$hostname \
    PWDLESS_PID=$$ \
    PWDLESS_SSH=$PWDLESS_SSH_BIN \
    SSH_ASKPASS=$PWDLESS_SELF \
    SSH_ASKPASS_REQUIRE=force \
    exec "$PWDLESS_SSH_BIN" -o NumberOfPasswordPrompts=1 -- "$alias" "$@"
}

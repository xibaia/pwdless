# shellcheck shell=sh disable=SC3043
# `pwdless _complete`: the host list for shell completions, one "<alias>\t<user>@<host>" per line.
# Reads the host files directly instead of asking ssh, so that pressing Tab stays fast.

cmd__complete() {
  local alias=''
  for alias in $(hosts_all); do
    printf '%s\t%s@%s\n' "$alias" "$(host_field "$alias" User)" "$(host_field "$alias" HostName)"
  done
}

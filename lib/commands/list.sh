# shellcheck shell=sh disable=SC3043
# `pwdless list`.

cmd_list() {
  local alias='' user='' host='' port='' password='' master=''

  require_tools
  if [ -z "$(hosts_all)" ]; then
    printf 'No hosts yet. Add one with: pwdless add <alias>\n'
    return 0
  fi

  printf '%-22s %-38s %-9s %s\n' 'HOST' 'USER@HOST:PORT' 'PASSWORD' 'CONNECTION'
  for alias in $(hosts_all); do
    user=$(host_field "$alias" User)
    host=$(host_field "$alias" HostName)
    port=$(host_field "$alias" Port)
    port=${port:-22}
    if keychain_has "$alias"; then password=stored; else password=MISSING; fi
    # `ssh -O check` only talks to the local control socket; it never contacts the host.
    if "$PWDLESS_SSH_BIN" -O check "$alias" > /dev/null 2>&1; then master=reusable; else master=-; fi
    printf '%-22s %-38s %-9s %s\n' "$alias" "$user@$host:$port" "$password" "$master"
  done
}

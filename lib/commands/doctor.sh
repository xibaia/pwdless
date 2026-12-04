# shellcheck shell=sh disable=SC3043
# `pwdless doctor`: checks pwdless's own installation and every configured host.

doctor_report() {
  printf '%-5s %s\n' "$1" "$2"
  [ "$1" != FAIL ] || doctor_failed=1
}

cmd_doctor() {
  local alias='' configured='' effective='' dir=''

  doctor_failed=

  if [ "$(uname -s)" = Darwin ] && command -v security > /dev/null 2>&1; then
    doctor_report ok "the macOS Keychain is available"
  else
    doctor_report FAIL "pwdless needs the macOS Keychain, and this is $(uname -s)"
  fi

  if [ -n "$PWDLESS_SSH_BIN" ] && ssh_supports_askpass_require; then
    doctor_report ok "$("$PWDLESS_SSH_BIN" -V 2>&1) supports SSH_ASKPASS_REQUIRE"
  else
    doctor_report FAIL "OpenSSH 8.4 or newer is needed for SSH_ASKPASS_REQUIRE (found: ${PWDLESS_SSH_BIN:-no ssh})"
  fi

  if grep -qsxF "$PWDLESS_INCLUDE_LINE" "$PWDLESS_SSH_CONFIG"; then
    doctor_report ok "$PWDLESS_SSH_CONFIG includes pwdless's host files"
  else
    doctor_report FAIL "$PWDLESS_SSH_CONFIG does not include pwdless's host files (it is added by 'pwdless add')"
  fi

  # Host files name real machines, so the directory should stay private. File sync services are
  # known to loosen the mode of directories they bring back.
  dir=$(cd "$PWDLESS_DATA_DIR" 2> /dev/null && pwd -P) || dir=
  if [ -n "$dir" ] && [ "$(stat -f %Lp "$dir")" != 700 ]; then
    doctor_report warn "$dir is readable by other users (fix with: chmod 700 \"$dir\")"
  fi

  for alias in $(hosts_all); do
    configured=$(lower "$(host_field "$alias" HostName)")
    effective=$(lower "$(ssh_conf "$alias" hostname)")
    if [ -z "$effective" ]; then
      doctor_report FAIL "$alias: ssh cannot make sense of its configuration"
    elif [ "$effective" != "$configured" ]; then
      doctor_report FAIL "$alias: ssh would connect to $effective, not $configured: another Host block for '$alias' comes first"
    elif keychain_has "$alias"; then
      doctor_report ok "$alias ($effective): password stored"
    else
      doctor_report FAIL "$alias: no password in the Keychain (fix with: pwdless passwd $alias)"
    fi
  done

  [ -z "$doctor_failed" ] || exit 1
}

# shellcheck shell=sh disable=SC3043
# `pwdless add`: creates hosts/<alias>.conf and stores the host's password in the Keychain.

cmd_add() {
  local alias='' host='' user='' port=22 persist=4h name='' value='' answer=''

  while [ $# -gt 0 ]; do
    case $1 in
      # Accept --option=value by turning it into "--option value" and looping.
      --*=*)
        name=${1%%=*}
        value=${1#*=}
        shift
        set -- "$name" "$value" "$@"
        continue
        ;;
      --host | --user | --port | --persist)
        [ $# -ge 2 ] || usage_error "$1 needs a value"
        name=${1#--}
        eval "$name=\$2"
        shift 2
        ;;
      -*)
        usage_error "unknown option: $1"
        ;;
      *)
        [ -z "$alias" ] || usage_error "unexpected argument: $1"
        alias=$1
        shift
        ;;
    esac
  done

  require_tools
  validate_alias "$alias" || usage_error "invalid alias '${alias}': use letters, digits, dot, underscore or hyphen"
  host_exists "$alias" && die "'$alias' already exists"

  if [ -z "$host" ]; then
    [ -t 0 ] || usage_error "--host is required when there is no terminal"
    printf 'Host (IP address or domain name): '
    IFS= read -r host || die "could not read the host"
  fi
  matches_ascii "$host" '[a-zA-Z0-9.:-]+' || die "'$host' is not a valid host name"
  if [ -z "$user" ]; then
    user=$PWDLESS_CURRENT_USER
    if [ -t 0 ]; then
      printf 'User [%s]: ' "$user"
      IFS= read -r answer && user=${answer:-$user}
    fi
  fi
  matches_ascii "$user" '[a-zA-Z0-9._-]+' || die "'$user' is not a valid user name"
  matches_ascii "$port" '[0-9]+' || die "the port must be a number, got '$port'"
  # ssh accepts a number of seconds, optionally with a unit, or "no".
  matches_ascii "$persist" '([0-9]+[smhdw]?|no)' || die "'$persist' is not a duration (e.g. 4h) or \"no\""

  # Refuse a name the user's own ssh configuration already uses for another host.
  if [ "$(lower "$(ssh_conf "$alias" hostname)")" != "$(lower "$alias")" ]; then
    die "'$alias' is already used in $PWDLESS_SSH_CONFIG"
  fi

  # The password goes in first: if the user abandons the prompt, nothing else has been written.
  local had_password=''
  if keychain_has "$alias"; then had_password=1; fi
  keychain_set "$alias"
  if ! update_ssh_include add; then
    if [ -z "$had_password" ]; then
      keychain_delete "$alias" || warn "could not remove the password just stored for '$alias'"
    fi
    return 1
  fi

  mkdir -p "$PWDLESS_HOSTS_DIR" || die "cannot create $PWDLESS_HOSTS_DIR"
  chmod 700 "$PWDLESS_DATA_DIR" "$PWDLESS_HOSTS_DIR"
  {
    printf '# Managed by pwdless. Feel free to edit; pwdless only needs the Host line.\n'
    printf 'Host %s\n' "$alias"
    printf '  HostName %s\n' "$host"
    printf '  User %s\n' "$user"
    [ "$port" = 22 ] || printf '  Port %s\n' "$port"
    if [ "$persist" != no ]; then
      printf '  ControlMaster auto\n'
      printf '  ControlPath %s\n' "$PWDLESS_CONTROL_PATH"
      printf '  ControlPersist %s\n' "$persist"
    fi
  } > "$(host_file "$alias")"
  chmod 600 "$(host_file "$alias")"

  printf "Added '%s'. Connect with: pwdless %s\n" "$alias" "$alias"
}

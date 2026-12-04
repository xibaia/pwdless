# shellcheck shell=sh disable=SC3043
# `pwdless sync init <dir>`: moves pwdless's data directory into <dir> and leaves a symlink behind, so
# that any file sync (iCloud Drive, a git repository, Syncthing) can carry it to other Macs.

cmd_sync() {
  local dir='' created='' data=''

  [ "${1:-}" = init ] || usage_error "usage: pwdless sync init <dir>"
  dir=${2:-}
  [ -n "$dir" ] || usage_error "usage: pwdless sync init <dir>"

  if [ -L "$PWDLESS_DATA_DIR" ]; then
    die "pwdless already syncs: $PWDLESS_DATA_DIR -> $(readlink "$PWDLESS_DATA_DIR")"
  fi
  [ -d "$dir" ] || created=1
  mkdir -p "$dir" || die "cannot create $dir"
  dir=$(cd "$dir" && pwd -P)
  # The data directory cannot be moved into itself: the copy would nest it without end.
  if [ -d "$PWDLESS_DATA_DIR" ]; then
    data=$(cd "$PWDLESS_DATA_DIR" && pwd -P)
    case $dir in
      "$data" | "$data"/*)
        [ -z "$created" ] || rmdir "$dir"
        die "$dir is pwdless's data directory itself, or lies inside it"
        ;;
    esac
  fi

  if [ -d "$PWDLESS_DATA_DIR" ]; then
    [ -z "$(ls -A "$dir")" ] || die "$dir is not empty"
    # Copy first and remove afterwards: a failure halfway leaves the original in place.
    cp -Rp "$PWDLESS_DATA_DIR/." "$dir/" || die "cannot copy $PWDLESS_DATA_DIR to $dir"
    rm -rf "$PWDLESS_DATA_DIR"
  fi
  mkdir -p "$(dirname "$PWDLESS_DATA_DIR")" || die "cannot create $(dirname "$PWDLESS_DATA_DIR")"
  ln -s "$dir" "$PWDLESS_DATA_DIR" || die "cannot link $PWDLESS_DATA_DIR to $dir"
  chmod 700 "$dir"

  printf "pwdless's data now lives in %s\n" "$dir"
}

# shellcheck shell=sh disable=SC3043
# `pwdless help`.

cmd_help() {
  cat << 'EOF'
pwdless — zero-prompt SSH for hosts that only accept a password

Usage:
  pwdless <alias> [command...]     Connect to a host, or run one command on it
  pwdless add <alias> [options]    Add a host and store its password in the Keychain
                                  --host HOST   IP address or domain name
                                  --user USER   login user (default: you)
                                  --port PORT   default 22
                                  --persist N   keep the connection open for reuse for N
                                                (e.g. 4h, the default), or "no"
  pwdless list                     List hosts
  pwdless passwd <alias>           Store a new password for a host
  pwdless rm <alias> [--yes]       Remove a host and its stored password
  pwdless doctor                   Check the installation and every host
  pwdless sync init <dir>          Move pwdless's data directory into <dir>
  pwdless completion install|uninstall|path [fish|zsh|bash]
  pwdless uninstall [--yes]        Remove pwdless's files; hosts and passwords are kept
  pwdless help                     Show this help
  pwdless --version                Show the version

`pwdless add` and `pwdless passwd` read the password from the terminal. Without a terminal they
read it from standard input, as two identical lines.
EOF
}

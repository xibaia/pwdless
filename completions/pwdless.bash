# Completion for pwdless. Written by `pwdless completion install`; edits here will be overwritten.
# Needs bash-completion.

_pwdless() {
  local cur hosts
  COMPREPLY=()
  cur=${COMP_WORDS[COMP_CWORD]}
  case ${COMP_WORDS[1]} in
  passwd | rm)
    if [ "$COMP_CWORD" -eq 2 ]; then
      hosts=$(command pwdless _complete 2>/dev/null | cut -f1)
      COMPREPLY=($(compgen -W "$hosts" -- "$cur"))
    fi
    ;;
  add)
    COMPREPLY=($(compgen -W "--host --user --port --persist" -- "$cur"))
    ;;
  rm | uninstall)
    COMPREPLY=($(compgen -W "--yes" -- "$cur"))
    ;;
  sync)
    COMPREPLY=($(compgen -W "init" -- "$cur"))
    ;;
  completion)
    COMPREPLY=($(compgen -W "install uninstall path fish zsh bash" -- "$cur"))
    ;;
  *)
    if [ "$COMP_CWORD" -eq 1 ]; then
      hosts=$(command pwdless _complete 2>/dev/null | cut -f1)
      COMPREPLY=($(compgen -W "add list passwd rm doctor sync completion uninstall help --help --version $hosts" -- "$cur"))
    fi
    ;;
  esac
}

complete -F _pwdless pwdless

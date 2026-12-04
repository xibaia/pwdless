# Completion for pwdless. Written by `pwdless completion install`; edits here will be overwritten.

function __fish_pwdless_hosts
    command pwdless _complete 2>/dev/null
end

complete -c pwdless -f
complete -c pwdless -n '__fish_use_subcommand' -a add -d 'Add a host and store its password in the Keychain'
complete -c pwdless -n '__fish_use_subcommand' -a list -d 'List hosts'
complete -c pwdless -n '__fish_use_subcommand' -a passwd -d 'Store a new password for a host'
complete -c pwdless -n '__fish_use_subcommand' -a rm -d 'Remove a host and its stored password'
complete -c pwdless -n '__fish_use_subcommand' -a doctor -d 'Check the installation and every host'
complete -c pwdless -n '__fish_use_subcommand' -a sync -d "Move pwdless's data directory"
complete -c pwdless -n '__fish_use_subcommand' -a completion -d 'Install or remove shell completions'
complete -c pwdless -n '__fish_use_subcommand' -a uninstall -d "Remove pwdless's files (hosts and passwords are kept)"
complete -c pwdless -n '__fish_use_subcommand' -a help -d 'Show help'
complete -c pwdless -n '__fish_use_subcommand' -s h -l help -d 'Show help'
complete -c pwdless -n '__fish_use_subcommand' -s V -l version -d 'Show version'

# Without a subcommand the first word is a host.
complete -c pwdless -n 'not __fish_seen_subcommand_from add list passwd rm doctor sync completion uninstall help' -a '(__fish_pwdless_hosts)' -d 'pwdless host'
complete -c pwdless -n '__fish_seen_subcommand_from passwd rm' -a '(__fish_pwdless_hosts)' -d 'pwdless host'

complete -c pwdless -n '__fish_seen_subcommand_from add' -l host -r -d 'IP address or domain name'
complete -c pwdless -n '__fish_seen_subcommand_from add' -l user -r -d 'Login user'
complete -c pwdless -n '__fish_seen_subcommand_from add' -l port -r -d 'Port'
complete -c pwdless -n '__fish_seen_subcommand_from add' -l persist -r -d 'How long to keep the connection reusable (e.g. 4h), or no'

complete -c pwdless -n '__fish_seen_subcommand_from rm uninstall' -s y -l yes -d 'Do not ask for confirmation'

complete -c pwdless -n '__fish_seen_subcommand_from sync; and not __fish_seen_subcommand_from init' -a init -d "Move the data directory into a directory"
complete -c pwdless -n '__fish_seen_subcommand_from sync; and __fish_seen_subcommand_from init' -F

complete -c pwdless -n '__fish_seen_subcommand_from completion; and not __fish_seen_subcommand_from install uninstall path' -a 'install uninstall path'
complete -c pwdless -n '__fish_seen_subcommand_from completion; and __fish_seen_subcommand_from install uninstall path' -a 'fish zsh bash'

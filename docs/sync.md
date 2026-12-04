# Using pwdless on several Macs

pwdless keeps two things, and only one of them is in a file.

| What | Where | How it travels |
|---|---|---|
| Host definitions: alias, host name, user, port | `~/.config/pwdless/hosts/<alias>.conf` | Any file sync, see below |
| Passwords | the Keychain | iCloud Keychain, if you have it on. pwdless has no part in it. |

## Host definitions

`pwdless sync init <dir>` moves pwdless's data directory to `<dir>` and leaves a link behind, so that
pwdless keeps finding it where it expects it:

```
pwdless sync init "$HOME/Library/Mobile Documents/com~apple~CloudDocs/pwdless"
```

From then on, whatever puts `<dir>` on your other Macs carries the host definitions along. iCloud
Drive, a private git repository, Syncthing, a dotfiles manager: each of them does, as long as it
copies files as they are.

On the next Mac:

```
git clone https://github.com/xibaia/pwdless.git && sh pwdless/install.sh
pwdless sync init "<the same directory>"
```

Do that before adding hosts there. When `~/.config/pwdless` already exists and the synced directory
is not empty, `sync init` refuses, so that nothing gets overwritten; merge the two by hand.

Three things to know:

- `sync init` moves everything in `~/.config/pwdless`, not only the hosts.
- `pwdless doctor` warns when the synced directory is readable by other users. File sync services are
  known to bring a directory back with looser permissions, and host files name real machines.
  `chmod 700` on the directory fixes it.
- With iCloud Drive, keep the directory downloaded on a Mac you work from offline: in the Finder,
  the directory's context menu has *Keep Downloaded*.

## Passwords

Passwords do not travel with the files, and should not: a synced folder is the wrong place for
them. With iCloud Keychain on, the Keychain takes care of it by itself
(System Settings → Apple ID → iCloud → Passwords and Keychain).

Otherwise store them again on each Mac, which is one command per host:

```
pwdless passwd buildbox
```

`pwdless list` and `pwdless doctor` show which hosts still need one.

## Leaving it

Move the directory back:

```
[ -L ~/.config/pwdless ] && rm ~/.config/pwdless    # the link, not the directory
mv "<dir>" ~/.config/pwdless
```

# What pwdless protects, and what it does not

## The short version

pwdless exists so that a password is never written where it can be read: not in a file, not on a
command line, not in shell history, not in a process list, not in a chat with a model. It does not
exist to hide a password from a program that runs as you. macOS lets every program of yours read
your Keychain, and pwdless cannot change that.

If the second part is what you need, read
[Keeping passwords away from AI coding tools](agent-guard.md), and consider running the agent
under another macOS user.

## Who is stopped, and by what

| Attacker | Stopped? | By what |
|---|---|---|
| Someone who gets a copy of your files: a backup, a dotfiles repository, a synced folder, a file an agent was asked to read | Yes | There is no password in any file. The host files hold a host name, a user and a port. |
| Someone who reads shell history, a process list, a CI log or a transcript | Yes | The password is never an argument, never in an environment variable, never printed. |
| Another user of the Mac, or a program running as one | Yes | Your login Keychain, and files with mode 700 and 600. |
| A program running as you, which asks the Keychain for the password | **No** | That is what the Keychain is for. See below. |
| A server that is not the one you meant | Partly | pwdless hands the password only to the ssh it started, and only for the host it was told. The host key is confirmed by a person, the first time. |
| An administrator with root, or malware that already runs with your privileges | No | Nothing in pwdless helps against that. |

## How the password travels

**Storing it.** In a terminal, `pwdless add` and `pwdless passwd` run macOS's own
`security add-generic-password`, which turns off echo and reads the password from the terminal
itself. pwdless never holds it. Without a terminal the password has to arrive on standard input, and
pwdless reads it into a shell variable in order to check it: it is in pwdless's memory for a moment and
gone when the process exits. Nothing is written to disk.

The Keychain item has the service `pwdless/<alias>` and the label `pwdless: <alias>`. Its account name
is the alias as well, so the item is found by the alias alone, and a new password replaces the
old one whatever else was changed in the host file.

**Using it.** `pwdless <alias>` replaces itself with `ssh`, after setting `SSH_ASKPASS` to pwdless and
`SSH_ASKPASS_REQUIRE` to `force`. When the server asks for a password, ssh starts pwdless as a helper
process, with the prompt as its only argument, and reads the answer from a pipe. The helper answers
after three checks:

1. The process that asked is the ssh process that pwdless started. Its PID was passed along, and ssh
   kept it because pwdless `exec`s into ssh. Anything else that starts pwdless with `PWDLESS_ASKPASS=1`
   gets nothing.
2. It is a password question. The confirmation of a host key, a verification code or a key
   passphrase is put to the person at the terminal, and fails when there is no terminal.
3. When the prompt names a host, as in `deploy@203.0.113.10's password:`, it is the host pwdless was
   told to connect to.

These checks are about giving the right password to the right process. They are not a defense
against a program of yours that wants the password, because such a program does not need pwdless: it
can run `security` itself.

pwdless hands ssh nothing but the alias and the command for the remote host. Everything that follows
the alias on the pwdless command line is that command, so no option can be slipped in: not one that
sends the connection, and with it the password, to another host, not one that switches off the
check of the host key.

**Checking it.** `pwdless list` and `pwdless doctor` ask the Keychain whether an item exists. They never
ask for the password.

## What remains possible, and what helps

A program that runs as you, an AI coding tool included, can:

1. Run `security find-generic-password -s pwdless/<alias> -w` and read the password. The item was
   created by `security`, so `security` may read it without asking anyone. The helper cannot be
   the only program that may: as long as it is a shell script, the Keychain would have to trust
   the shell, and with it every shell script of yours.
2. Run `pwdless <alias>`, or plain `ssh <alias>` while a connection is reusable, and act on the host
   as you. Plain ssh takes its options as always. The socket of a reusable connection is
   `~/.ssh/pwdless-cm-<hash>`, and it lives as long as `ControlPersist` says, 4 hours by default.
   `ssh -O exit <alias>` closes it at once.

What helps:

- **Instructions and a hook** for the agent: [agent-guard.md](agent-guard.md). They stop the
  routine case.
- **`--persist no`** on a host whose connection should not outlive the terminal that opened it.
- **Another macOS user** for the agent. Of the three, the only one that is a boundary rather than
  a rule.

## Not in scope

- The server side: what a server does with a password it receives, and who else gets to see it.
  Use passwords only with servers you trust, as with any password login.
- Root, and anything that already runs with your privileges before pwdless does.
- Secrets other than SSH passwords. Database and API credentials belong in a Keychain item of
  their own, or in a secret manager.

# 1. The shape of pwdless

**Status:** proposed
**Date:** 2026-12-04
**Spec:** none. The reasoning is in [the threat model](../threat-model.md).
**Deciders:** Kim Stone

## Context

Some hosts take a password and nothing else. The ways to avoid typing it each time all put the
password where it can be read: a file, `sshpass` and its environment variable, a command line.
The goal was a way that does not, on macOS, small enough to be read in an afternoon.

## Decision

1. **A POSIX shell script, not a binary.** What it needs is on every Mac: the `security` command
   for the Keychain, and ssh's own `SSH_ASKPASS` mechanism. A binary could tie the Keychain item
   to itself; see the alternatives.
2. **pwdless never holds the password when a person is present.** `security` reads it from the
   terminal itself. Without a terminal it arrives on standard input, and pwdless checks it before
   passing it on, because `security` stores an empty password and reports success otherwise.
3. **The password reaches ssh the way a typed one would.** `pwdless <alias>` becomes ssh through
   `exec`, with pwdless set as the askpass program. When ssh asks, pwdless answers, after checking that
   the asking process is the ssh it started, that the question is a password question, and that
   the host in the question is the host it was told.
4. **pwdless forwards no ssh options.** Everything after the alias is the command for the remote
   host. An option after the alias could send the connection elsewhere.
5. **One file per host under `~/.config/pwdless/hosts/`, and one `Include` line at the top of
   `~/.ssh/config`.** ssh uses the first value it meets, so nothing later in the user's file can
   override a host that pwdless defines. The files are ordinary ssh configuration and may be edited.
6. **The boundary is stated, not papered over.** A program running as the user can read the
   Keychain, with or without pwdless. The guard for AI coding tools is a fence, and says so.

## Consequences

- Nothing to build and no dependencies. Anyone who can read a shell script can read pwdless.
- macOS only, for as long as the Keychain is reached through `security`.
- The largest gap stays open in this design: the Keychain item that any program of the user's may
  read. Closing it needs a compiled helper (decision 1).
- `pwdless <alias>` has no options. That surprises people at first; options belong to `ssh <alias>`.
- A wrong password is sent once, so servers with fail2ban do not ban the machine.

## Alternatives considered

- **`sshpass`.** The password is an argument or an environment variable, and it is a third-party
  program.
- **Connection reuse alone.** No password stored anywhere, but typed once per persist period.
- **A compiled helper that owns the Keychain item.** It could be the only program the item trusts,
  which closes the gap above. Deferred: a toolchain, a build and a release per architecture.
  Candidate for a later version.
- **The user's `~/.ssh/config` edited in place**, one `Host` block per host. Rejected: it mixes
  pwdless's material with the user's, and `pwdless rm` would mean editing someone else's file.

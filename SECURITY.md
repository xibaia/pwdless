# Security policy

## Scope

pwdless handles SSH passwords on macOS. A security problem is anything that puts a stored password
where it does not belong: a file, a log, a command line, another process, another host.

The following are known and documented, and are not vulnerabilities:

- A program that runs as your user can read the passwords out of the Keychain, with or without
  pwdless. So can an AI coding tool. [What helps against it](docs/agent-guard.md) is a hook, and for
  a real boundary another macOS user.
- `pwdless <alias>` takes no ssh options. Everything after the alias is the command for the remote
  host, so none can be added through pwdless.
- The first connection to a host asks a person to confirm the host key. pwdless does not answer that
  question.

[The threat model](docs/threat-model.md) has the complete picture.

## Reporting a vulnerability

Please do not open a public issue. Use GitHub's private vulnerability reporting on the
repository: *Security* tab, *Report a vulnerability*. Include the pwdless version (`pwdless --version`),
the macOS version, and what you found. You should hear back within a week.

Anything else is welcome as an ordinary issue.

## Supported versions

| Version | Supported |
|---|---|
| 0.1.x | yes |

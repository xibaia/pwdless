# Keeping passwords away from AI coding tools

An AI coding tool runs shell commands as you. Left alone, it can do two things you may not want:

1. **Read a password out of the Keychain.** Ask it to "check whether the stored password is right"
   and you get `security find-generic-password -s pwdless/demo -w`. The password is in the
   transcript and on its way to the model.
2. **Connect to a host that pwdless manages**, with `pwdless demo` or plain `ssh demo`, and do on it
   whatever you could. Before pwdless, a host that only takes a password was out of the agent's
   reach: there was nobody to type it. Now there is. For a test server that may be just what you
   want. For the others it is not.

pwdless cannot stop either. It is a shell script, and any program of yours can do the same. What you
can do is tell the tool not to, in its instructions, and make the tool refuse, with a hook that
runs before each shell command. The hook is `contrib/agent-guard.sh`.

## What the guard refuses

| Command | Why |
|---|---|
| `security`, whatever its arguments | reads passwords out of the Keychain, `-w`, `-g` and `dump-keychain -d` included |
| `pwdless <host>`, and `ssh`, `scp`, `sftp`, `rsync` to a host that pwdless manages | connects to it. The host may be allowed, see below. |

It looks at where a command starts: at the beginning, after `;`, `&&`, `||`, a pipe, a line break,
inside `$(...)` or backticks, and after `sudo`, `env`, `xargs`, `exec` or `command`, with or
without a path. `pwdless list`, `pwdless doctor`, `pwdless add` and the other subcommands pass. So do
hosts that pwdless does not manage, and commands that merely mention the word `security`.

## Set it up

1. Copy the script somewhere stable and say which hosts the agent may reach:

   ```
   cp contrib/agent-guard.sh ~/.local/bin/pwdless-agent-guard
   chmod +x ~/.local/bin/pwdless-agent-guard
   ```

   Open the copy and fill in `ALLOWED_HOSTS`. Leave it empty and the agent cannot connect to any
   host that pwdless manages. It sees no password either way, but on an allowed host it can do
   anything you can.

2. Register the script as a hook that runs before each shell command. Merge this into the file;
   it is rare that the file is otherwise empty.

   Claude Code, in `~/.claude/settings.json`:

   ```json
   {
     "hooks": {
       "PreToolUse": [
         {
           "matcher": "Bash",
           "hooks": [
             {
               "type": "command",
               "command": "\"$HOME/.local/bin/pwdless-agent-guard\"",
               "timeout": 10
             }
           ]
         }
       ]
     }
   }
   ```

   ZCode, in `~/.zcode/cli/config.json`:

   ```json
   {
     "hooks": {
       "enabled": true,
       "events": {
         "PreToolUse": [
           {
             "matcher": "Bash",
             "hooks": [
               {
                 "type": "command",
                 "command": "\"$HOME/.local/bin/pwdless-agent-guard\"",
                 "timeout": 10
               }
             ]
           }
         ]
       }
     }
   }
   ```

   Any other tool will do as well, as long as it has a hook that runs before a shell command and
   takes exit code 2 for no.

3. Check that it works. First the script:

   ```
   echo '{"tool_name":"Bash","tool_input":{"command":"security version"}}' | ~/.local/bin/pwdless-agent-guard; echo "exit $?"
   ```

   `exit 2` and a message is right. Then the wiring: ask the agent to run `security version`,
   which does no harm. It should report that the guard refused. If the command runs, the hook is
   not registered.

4. Put the rule into the tool's instructions as well (`AGENTS.md`, `CLAUDE.md`). A hook knows the
   patterns it was written for; the instructions cover the rest, and tell the agent what to do
   when it is refused:

   ```
   Never read a password out of the macOS Keychain. Do not run `security find-generic-password`
   with -w or -g, `security dump-keychain -d`, or anything else that prints a stored password.
   `pwdless list` and `pwdless doctor` tell you whether a password is stored; that is all you need.

   Do not connect to a host that pwdless manages unless I asked for it in this conversation. When
   the pwdless guard refuses a command, stop and tell me. Do not find another way to run it.
   ```

## What the guard is not

**It is a fence, not a wall.** It recognizes commands by their shape. An agent that sets out to
get around it can: `bash -c "pwdless demo"`, a script that it writes to a file and runs, a copy of
the pwdless scripts, a program that talks to the Keychain through a library. Nothing that runs as
you can be kept out of your Keychain by a pattern.

**A hook is not always in the way.** It only sees shell commands the tool runs through the one
tool the hook is registered for.

**Removing a password is refused too.** `pwdless uninstall` leaves the passwords in the Keychain and
names the `security` command that removes them. With the guard on, that command is yours to run.

## When a fence is not enough

Create a second macOS user for the agent, and run it there. That user has a Keychain of its own
and no access to yours, and it has no password for any host unless you put one there. Of
everything on this page, that is the only measure the agent cannot think its way around.

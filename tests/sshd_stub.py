#!/usr/bin/env python3
"""A throw-away SSH server for pwdless's integration tests.

It speaks just enough SSH for the tests: one user, one password, either password or
keyboard-interactive authentication, and a handful of fixed commands. It listens on 127.0.0.1
only, needs no privileges, and writes every authentication attempt to a log file so that tests
can count them. Passwords never reach that log.

    sshd_stub.py --port 0 --port-file PORT_FILE --user NAME --password SECRET --log LOG
                 [--keyboard-interactive-user NAME]
"""

import argparse
import socket
import threading
import time

import paramiko

LOG_LOCK = threading.Lock()


class StubServer(paramiko.ServerInterface):
    def __init__(self, user, password, interactive_user, log):
        self.user = user
        self.password = password
        self.interactive_user = interactive_user
        self.log = log
        self.sessions = {}  # channel id -> ("exec", command) or ("shell", "")
        self.interactive_login = None
        self.transport = None  # set by main(), for the tunnels

    def accepts(self, username, secret):
        # Both test users share the one test password.
        return username in (self.user, self.interactive_user) and secret == self.password

    def record(self, method, username, ok):
        with LOG_LOCK, open(self.log, "a", encoding="utf-8") as log:
            log.write("%s %s %s\n" % (method, username, "ok" if ok else "failed"))

    def get_allowed_auths(self, username):
        return "keyboard-interactive" if username == self.interactive_user else "password"

    def check_auth_password(self, username, password):
        ok = self.accepts(username, password)
        self.record("password", username, ok)
        return paramiko.AUTH_SUCCESSFUL if ok else paramiko.AUTH_FAILED

    def check_auth_interactive(self, username, submethods):
        # One prompt, typed without echo. paramiko passes the responses back without the user
        # name, so it has to be remembered here.
        self.interactive_login = username
        return paramiko.InteractiveQuery("Password", "", ("Password: ", False))

    def check_auth_interactive_response(self, responses):
        ok = self.accepts(self.interactive_login, responses[0] if responses else None)
        self.record("keyboard-interactive", self.interactive_login, ok)
        return paramiko.AUTH_SUCCESSFUL if ok else paramiko.AUTH_FAILED

    def check_channel_request(self, kind, chanid):
        return paramiko.OPEN_SUCCEEDED

    def check_channel_exec_request(self, channel, command):
        self.sessions[channel.chanid] = ("exec", command.decode("utf-8"))
        return True

    def check_channel_shell_request(self, channel):
        self.sessions[channel.chanid] = ("shell", "")
        return True

    def check_channel_direct_tcpip_request(self, chanid, origin, destination):
        # ssh asks this of the connection to a jump host (ProxyJump): open a tunnel to the
        # destination and pass bytes through.
        threading.Thread(target=serve_tunnel, args=(self, chanid, destination), daemon=True).start()
        return paramiko.OPEN_SUCCEEDED


def channel_of(transport, chanid):
    """The channel object behind a channel id, or None. Only the transport's private map knows
    this; paramiko 5 keeps a ChannelMap there, older versions a plain dict. Both answer get()."""
    channels = getattr(transport, "channels", None)
    if channels is None:
        channels = transport._channels
    return channels.get(chanid)


def serve_tunnel(server, chanid, destination):
    host, port = destination[:2]
    deadline = time.time() + 5
    channel = channel_of(server.transport, chanid)
    while channel is None and time.time() < deadline:
        time.sleep(0.01)
        channel = channel_of(server.transport, chanid)
    if channel is None:
        return
    channel.settimeout(30)
    try:
        sock = socket.create_connection((host, port), timeout=10)
    except OSError:
        channel.close()
        return
    sock.settimeout(30)

    def relay(read, write, finish):
        try:
            while True:
                data = read(4096)
                if not data:
                    break
                write(data)
        except (EOFError, OSError, paramiko.SSHException):
            pass
        finally:
            finish()

    def close_socket_write():
        try:
            sock.shutdown(socket.SHUT_WR)
        except OSError:
            pass

    def close_channel_write():
        try:
            channel.shutdown_write()
        except (EOFError, OSError, paramiko.SSHException):
            pass

    relays = [
        threading.Thread(target=relay, args=(channel.recv, sock.sendall, close_socket_write), daemon=True),
        threading.Thread(target=relay, args=(sock.recv, channel.sendall, close_channel_write), daemon=True),
    ]
    for relay_thread in relays:
        relay_thread.start()
    for relay_thread in relays:
        relay_thread.join()
    channel.close()
    sock.close()


def run_command(command):
    """Returns (output, exit status) for the few commands the tests rely on."""
    words = command.split()
    if not words:
        return "", 0
    if words[0] == "hostname":
        return "sshd-stub\n", 0
    if words[0] == "echo":
        return " ".join(words[1:]) + "\n", 0
    if words[0] == "exit":
        return "", int(words[1]) if len(words) > 1 else 0
    if words == ["true"]:
        return "", 0
    return "sshd-stub: cannot run %r\n" % command, 127


def serve_session(channel, server):
    channel.settimeout(30)
    deadline = time.time() + 30
    while channel.chanid not in server.sessions:
        if not channel.active or time.time() > deadline:
            return
        time.sleep(0.02)
    kind, command = server.sessions[channel.chanid]
    if kind == "exec":
        output, status = run_command(command)
    else:
        output, status = "sshd-stub: interactive shells are not supported\n", 1
    channel.send(output)
    channel.send_exit_status(status)
    channel.close()


def serve_transport(transport, server):
    """Handles every session of one connection. ssh opens further sessions on the same connection
    when it reuses it (ControlMaster), so accepting once is not enough."""
    while transport.is_active():
        try:
            channel = transport.accept(timeout=1)
        except (EOFError, OSError, paramiko.SSHException):
            return
        if channel is not None:
            threading.Thread(target=serve_session, args=(channel, server), daemon=True).start()


def main():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--port", type=int, default=0, help="0 picks a free port")
    parser.add_argument("--port-file", required=True, help="where the chosen port is written")
    parser.add_argument("--user", required=True)
    parser.add_argument("--password", required=True)
    parser.add_argument("--log", required=True, help="file that authentication attempts go to")
    parser.add_argument(
        "--keyboard-interactive-user",
        help="a user name that has to authenticate through keyboard-interactive",
    )
    args = parser.parse_args()

    listener = socket.socket()
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", args.port))
    listener.listen(16)
    with open(args.port_file, "w", encoding="utf-8") as port_file:
        port_file.write("%d\n" % listener.getsockname()[1])
    print("sshd-stub listening on 127.0.0.1:%d" % listener.getsockname()[1], flush=True)

    host_key = paramiko.ECDSAKey.generate()
    while True:
        client, _ = listener.accept()
        server = StubServer(args.user, args.password, args.keyboard_interactive_user, args.log)
        try:
            transport = paramiko.Transport(client)
            transport.add_server_key(host_key)
            server.transport = transport
            transport.start_server(server=server)
        except (EOFError, OSError, paramiko.SSHException):
            continue  # a client that gave up during the handshake
        threading.Thread(target=serve_transport, args=(transport, server), daemon=True).start()


if __name__ == "__main__":
    main()

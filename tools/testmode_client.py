#!/usr/bin/env python3
"""
Minimal test-mode IPC client for AltirraSDL.

Launches AltirraSDL with --test-mode (and any cart args you pass after `--`),
talks to its Unix domain socket, and gives you a small Python API:

    with TestModeSession(args=["--cartmapper", "1", "--cart", "rom.bin"]) as t:
        t.send("ping")
        snap = t.mem_read(0x00, 256)        # returns list[int] of 256 bytes
        t.send("wait_frames 60")
        t.screenshot("/tmp/shot.bmp")

The session owns the Altirra child process and ensures it exits cleanly on
__exit__ (sends 'quit', waits up to 5 s, SIGKILLs on timeout).  This is the
discipline written down in feedback_dont_lose_track_of_altirra.

Usage as a one-shot CLI:
    python3 testmode_client.py -- <altirra_args>...
    then on stdin send raw verb lines, get JSON back.
"""

import json
import os
import re
import socket
import subprocess
import sys
import time
from typing import Optional, Sequence


ALTIRRA = os.environ.get(
    "ALTIRRA_SDL",
    os.path.expanduser(
        "~/git/AltirraSDL/build/linux-release/src/AltirraSDL/AltirraSDL"
    ),
)


class TestModeSession:
    """Spawns an AltirraSDL process and exposes a command-response API."""

    def __init__(self, args: Optional[Sequence[str]] = None, recv_timeout: float = 8.0):
        self.args = list(args) if args else []
        self.proc: Optional[subprocess.Popen] = None
        self.sock: Optional[socket.socket] = None
        self.sockpath: Optional[str] = None
        self.recv_timeout = recv_timeout

    # ---- lifecycle -------------------------------------------------------
    def __enter__(self):
        self.start()
        return self

    def __exit__(self, exc_type, exc_val, exc_tb):
        self.shutdown()

    def start(self):
        # Clean any stale sockets first so ls -t doesn't find an old one.
        for f in os.listdir("/tmp"):
            if f.startswith("altirra-test-") and f.endswith(".sock"):
                try:
                    os.unlink(f"/tmp/{f}")
                except OSError:
                    pass

        cmd = [ALTIRRA, "--test-mode"] + self.args
        self.proc = subprocess.Popen(
            cmd,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

        # Wait for the socket to appear (timeout 10s).
        deadline = time.time() + 10.0
        while time.time() < deadline:
            socks = [
                f for f in os.listdir("/tmp")
                if f.startswith("altirra-test-") and f.endswith(".sock")
            ]
            if socks:
                self.sockpath = f"/tmp/{socks[0]}"
                break
            if self.proc.poll() is not None:
                raise RuntimeError(
                    f"Altirra exited before opening a socket "
                    f"(exit code {self.proc.returncode})"
                )
            time.sleep(0.1)
        else:
            self.shutdown()
            raise RuntimeError("Altirra did not open a test-mode socket")

        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(self.recv_timeout)
        self.sock.connect(self.sockpath)

    def shutdown(self):
        # Try a clean quit first (kindly tell Altirra to bail).
        if self.sock is not None:
            try:
                self.send("quit")
            except Exception:
                pass
            try:
                self.sock.close()
            except Exception:
                pass
            self.sock = None

        if self.proc is not None:
            try:
                self.proc.wait(timeout=5.0)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait(timeout=2.0)
            self.proc = None

        if self.sockpath:
            try:
                os.unlink(self.sockpath)
            except OSError:
                pass
            self.sockpath = None

    # ---- protocol --------------------------------------------------------
    def send(self, line: str) -> dict:
        assert self.sock is not None
        payload = (line.strip() + "\n").encode()
        self.sock.sendall(payload)
        # Responses are JSON terminated by '\n'.
        buf = b""
        while not buf.endswith(b"\n"):
            chunk = self.sock.recv(65536)
            if not chunk:
                raise RuntimeError("connection closed by Altirra")
            buf += chunk
        return json.loads(buf.strip())

    def mem_read(self, addr: int, count: int = 1) -> list:
        resp = self.send(f"mem_read {addr:X} {count}")
        if not resp.get("ok"):
            raise RuntimeError(f"mem_read failed: {resp}")
        return resp["bytes"]

    def wait_frames(self, n: int = 1) -> None:
        resp = self.send(f"wait_frames {n}")
        if not resp.get("ok"):
            raise RuntimeError(f"wait_frames failed: {resp}")

    def screenshot(self, path: str) -> None:
        resp = self.send(f"screenshot {path}")
        if not resp.get("ok"):
            raise RuntimeError(f"screenshot failed: {resp}")

    # ---- controller input ------------------------------------------------
    # Joystick state is sticky on the AltirraSDL side: a direction or
    # the fire button stays held until either an opposite-axis press
    # cancels it, or `release_all` is sent.  Console switches use the
    # `down=True` (default) press or `down=False` release form.

    def input_joy(self, unit: int, action: str) -> None:
        """Press a joystick direction/trigger or release everything.

        action ∈ {"left", "right", "up", "down", "fire", "release_all"}
        """
        resp = self.send(f"input joy {unit} {action}")
        if not resp.get("ok"):
            raise RuntimeError(f"input joy failed: {resp}")

    def input_console(self, button: str, down: bool = True) -> None:
        """Press (down=True) or release (down=False) a console switch.

        button ∈ {"start", "select", "option"}
        """
        suffix = "" if down else " up"
        resp = self.send(f"input console {button}{suffix}")
        if not resp.get("ok"):
            raise RuntimeError(f"input console failed: {resp}")


# Pretty-printing helpers --------------------------------------------------

def hex_dump(bytes_: list, base: int = 0, width: int = 16) -> str:
    """Render a list of ints as a classic hex+ascii dump."""
    out = []
    for off in range(0, len(bytes_), width):
        row = bytes_[off:off + width]
        hex_part = " ".join(f"{b:02X}" for b in row)
        ascii_part = "".join(
            chr(b) if 32 <= b < 127 else "." for b in row
        )
        out.append(f"{base + off:04X}  {hex_part:<{width * 3}} {ascii_part}")
    return "\n".join(out)


if __name__ == "__main__":
    # Simple REPL: stdin -> Altirra, response -> stdout.
    args = sys.argv[1:]
    # Strip leading "--" if present.
    if args and args[0] == "--":
        args = args[1:]
    with TestModeSession(args=args) as t:
        print("Connected.  Type a verb, blank to quit.", file=sys.stderr)
        for line in sys.stdin:
            line = line.strip()
            if not line:
                break
            print(json.dumps(t.send(line)))

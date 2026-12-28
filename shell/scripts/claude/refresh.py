"""Ask the installed CLI to update its own usage cache on explicit refresh."""
import os
from pathlib import Path
import select
import subprocess
import termios
import time

from models import PROFILE, read_object


def last_reading():
    return (read_object(PROFILE).get("cachedUsageUtilization") or {}).get("fetchedAtMs") or 0


def refresh():
    before = last_reading()
    # /usage is an interactive local command. Give it a terminal, discard the
    # screen output and wait for the CLI's own cache. Never answer any prompts.
    master, slave = os.openpty()
    try:
        termios.tcsetwinsize(slave, (48, 120))
        with subprocess.Popen(["claude", "--safe-mode", "--ax-screen-reader", "/usage"],
                              cwd=Path.home(), start_new_session=True,
                              stdin=slave, stdout=slave, stderr=slave) as cli:
            try:
                deadline = time.monotonic() + 12
                previous = None
                while cli.poll() is None and time.monotonic() < deadline:
                    if select.select([master], [], [], 0.2)[0]:
                        os.read(master, 65536)
                    if PROFILE.exists():
                        modified = PROFILE.stat().st_mtime_ns
                        if modified != previous:
                            previous = modified
                            if last_reading() > before:
                                return True
                return last_reading() > before
            finally:
                if cli.poll() is None:
                    cli.terminate()
                    try:
                        cli.wait(timeout=2)
                    except subprocess.TimeoutExpired:
                        cli.kill()
    finally:
        os.close(slave)
        os.close(master)

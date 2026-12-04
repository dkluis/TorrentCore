#!/usr/bin/env python3
"""Interactive TorrentCore runbook runner. Deployment itself stays in install.zsh and the deploy tool."""
from __future__ import annotations

import argparse
import codecs
import json
import os
import shlex
import signal
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Callable, TextIO

GREEN = "\033[32m"
RED = "\033[31m"
RESET = "\033[0m"

PRODUCT = "TorrentCoreManagedApps"

# Installation-specific packages run only on their own Mac. A Shared package runs on any compatible Arm64 Mac.
MACHINE_NAMES = {
    "Dick": ("CA-Desktop", ("ca-desktop", "ca-desktop.local")),
    "Tom": ("toms-mac-mini-1", ("toms-mac-mini-1", "toms-mac-mini-1.local", "tom-host")),
}

# The same order and wording as the package Runbook. Commands are argument arrays relative to the DMG root.
STEPS: tuple[dict[str, Any], ...] = (
    {"id": "plan", "title": "Plan", "kind": "command", "argv": ["./install.zsh", "plan"],
     "instructions": "Shows what this package will change. Nothing is changed.", "mutates": False},
    {"id": "dry-run", "title": "Dry-run", "kind": "command", "argv": ["./install.zsh", "dry-run"],
     "instructions": "Checks the package and target without changing anything.", "mutates": False},
    {"id": "backup", "title": "Backup", "kind": "command", "argv": ["./install.zsh", "backup"],
     "instructions": "Creates a backup under ~/TorrentCore/.backups. Services keep running.", "mutates": False},
    {"id": "apply", "title": "Apply", "kind": "command", "argv": ["./install.zsh", "apply", "--confirm"],
     "instructions": "Run only during an explicitly approved deployment window. Stops, replaces, and restarts "
                     "Service and WebUI2.", "mutates": True},
    {"id": "verify", "title": "Verify", "kind": "command", "argv": ["./install.zsh", "verify"],
     "instructions": "Checks the installed apps, LaunchAgents, Service health and version, WebUI2, and port owners.",
     "mutates": False},
    {"id": "native-ui", "title": "Install TorrentCore Native UI", "kind": "manual",
     "instructions": "After verify succeeds, quit the existing TorrentCore UI. Drag TorrentCore.app onto the "
                     "Applications link in the mounted DMG and choose Replace if prompted.", "mutates": False},
    {"id": "dashboard", "title": "Confirm the Dashboard connects", "kind": "manual",
     "instructions": "Launch the UI and confirm its Dashboard connects to the verified Service.", "mutates": False},
)


class GuidedError(Exception):
    pass


def display(message: str, color: str | None = None, *, file: TextIO | None = None) -> None:
    stream = file if file is not None else sys.stdout
    shown = f"{color}{message}{RESET}" if color and stream.isatty() else message
    print(shown, file=stream, flush=True)


def load_release(package: Path) -> dict[str, Any]:
    path = package / "release.json"
    try:
        value = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, json.JSONDecodeError) as error:
        raise GuidedError(f"Could not read {path}: {error}") from error
    if not isinstance(value, dict) or value.get("product") != PRODUCT or not value.get("releaseId"):
        raise GuidedError("release.json does not describe a TorrentCore managed-app package.")
    return value


def local_names() -> set[str]:
    names = {socket.gethostname().lower(), socket.gethostname().split(".")[0].lower()}
    for key in ("ComputerName", "LocalHostName"):
        result = subprocess.run(["/usr/sbin/scutil", "--get", key], capture_output=True, text=True, check=False)
        if result.returncode == 0 and result.stdout.strip():
            names.add(result.stdout.strip().lower())
    return names


def check_machine(release: dict[str, Any], names: set[str]) -> str:
    installation = str(release.get("installation", ""))
    if installation == "Shared":
        return "Any compatible Arm64 Mac (Shared package)"
    if installation not in MACHINE_NAMES:
        raise GuidedError(f"Unknown package installation {installation or '<missing>'}; use the Runbook. Nothing was run.")
    machine, aliases = MACHINE_NAMES[installation]
    if release.get("machine") != machine:
        raise GuidedError(f"The {installation} package names machine {release.get('machine')}, not {machine}. Nothing was run.")
    if not names & set(aliases):
        raise GuidedError(f"This {installation} package is for {machine}; this Mac is {', '.join(sorted(names))}. "
                          "Nothing was run.")
    return machine


def choose_number(prompt: str, maximum: int) -> int:
    while True:
        answer = input(prompt).strip()
        if answer.isdigit() and 1 <= int(answer) <= maximum:
            return int(answer) - 1
        print(f"Enter a number from 1 to {maximum}.")


def confirm(prompt: str) -> bool:
    while True:
        answer = input(prompt + " [y/n]: ").strip().lower()
        if answer in {"y", "n"}:
            return answer == "y"
        print("Enter y to confirm or n to stop.")


def stream_command(args: list[str], package: Path, log: TextIO) -> int:
    """Shows live output (stdout and the apply progress on stderr) and keeps it in the session log."""
    process = subprocess.Popen(args, cwd=package, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=0)
    decoder = codecs.getincrementaldecoder("utf-8")("replace")
    logging_error: OSError | None = None
    try:
        assert process.stdout is not None
        while True:
            chunk = os.read(process.stdout.fileno(), 4096)
            output = decoder.decode(chunk, final=not chunk)
            if output:
                sys.stdout.write(output)
                sys.stdout.flush()
                try:
                    log.write(output)
                    log.flush()
                except OSError as error:
                    # Keep draining the command; do not abandon a running apply because the log failed.
                    logging_error = error
            if not chunk:
                break
        code = process.wait()
    except BaseException:
        if process.poll() is None:
            process.send_signal(signal.SIGINT)
        remaining, _ = process.communicate()
        if remaining:
            output = decoder.decode(remaining, final=True)
            sys.stdout.write(output)
            sys.stdout.flush()
            try:
                log.write(output)
                log.flush()
            except OSError:
                pass
        raise
    finally:
        if process.stdout is not None:
            process.stdout.close()
    if logging_error is not None:
        raise GuidedError(f"Could not save complete output: {logging_error}. Check the command outcome before any retry.")
    return code


def run_steps(package: Path, release: dict[str, Any], target: str, start: int, session: Path, log: TextIO,
              runner: Callable[[list[str], Path, TextIO], int] = stream_command) -> int:
    completed: list[str] = []
    session_log = session / "session.log"

    def report(message: str, color: str | None = None) -> None:
        display(message, color)
        log.write(message + "\n")
        log.flush()

    def stopped(index: int, reason: str, *, uncertain_change: bool = False) -> None:
        report(f"\nSTOPPED - {reason}\nLast completed in this session: {completed[-1] if completed else 'none'}")
        if index < len(STEPS):
            report(f"To carry on later: Choose which step to run next -> {STEPS[index]['title']}")
        report("Later steps were not run.")
        if uncertain_change:
            report("The failed or interrupted apply may have made changes; review its output and apply history "
                   "before running it again.")
        report(f"Session log: {session_log}")

    report(f"Release: {release['releaseId']}\nTarget: {target}\nSession log: {session_log}")
    if start:
        report("Earlier steps are not run or marked completed in this session:")
        for step in STEPS[:start]:
            report(f"  NOT RUN IN THIS SESSION - {step['title']}")
    for index in range(start, len(STEPS)):
        step = STEPS[index]
        report(f"\n{'=' * 60}\nStep {index + 1}/{len(STEPS)} - {step['title']}\n{step['instructions']}")
        started = time.monotonic()
        command_started = False
        try:
            if step["kind"] == "manual":
                if not confirm("Have you completed this action?"):
                    stopped(index, "Operator answered n.")
                    return 0
                report(f"CONFIRMED BY OPERATOR - {step['title']}", GREEN)
            else:
                args = list(step["argv"])
                report("Command: " + shlex.join(args))
                if not confirm(f"Run {step['title']} now?"):
                    stopped(index, "Operator answered n.")
                    return 0
                started = time.monotonic()
                command_started = True
                code = runner(args, package, log)
                if code != 0:
                    raise GuidedError(f"Command exited with code {code}.")
                report(f"PASSED - {step['title']} ({time.monotonic() - started:.1f}s)", GREEN)
            completed.append(step["title"])
            if index + 1 < len(STEPS):
                report(f"Next step: {STEPS[index + 1]['title']}")
        except (EOFError, KeyboardInterrupt):
            stopped(index, "Input ended or the operator interrupted the session. The active step is not confirmed.",
                    uncertain_change=command_started and step["mutates"])
            return 130
        except (GuidedError, OSError) as error:
            report(f"FAILED - {step['title']} ({time.monotonic() - started:.1f}s): {error}", RED)
            stopped(index, "Step did not pass.", uncertain_change=command_started and step["mutates"])
            return 1
    report("\nSELECTED SEQUENCE COMPLETED - All selected command steps passed and manual actions were confirmed by "
           "the operator. Earlier steps, if any, were not run in this session.", GREEN)
    report(f"Session log: {session_log}")
    return 0


def create_session(home: Path) -> Path:
    # Private logs under the deployment state survive DMG ejection and restarts.
    root = home / "TorrentCore/.deploy/guided"
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    return Path(tempfile.mkdtemp(prefix=time.strftime("%Y%m%d-%H%M%S-"), dir=root))


def main() -> int:
    parser = argparse.ArgumentParser(description="Guide the TorrentCore runbook, confirming each command or manual action.")
    parser.add_argument("--package-root", required=True)
    args = parser.parse_args()
    try:
        if not sys.stdin.isatty() or not sys.stdout.isatty():
            raise GuidedError("Run guided-install.zsh in an interactive Terminal.")
        if os.geteuid() == 0:
            raise GuidedError("Run as the target user, without sudo.")
        package = Path(args.package_root).resolve()
        if not (package / "install.zsh").is_file():
            raise GuidedError(f"install.zsh was not found in the package: {package}")
        release = load_release(package)
        target = check_machine(release, local_names())
        print(f"TorrentCore guided installation\nRelease: {release['releaseId']}\nTarget: {target}")
        print("\n1. Start at the first step\n2. Choose which step to run next")
        start = 0
        if choose_number("Selection: ", 2) == 1:
            for index, step in enumerate(STEPS, 1):
                print(f"{index}. {step['title']}")
            start = choose_number("Which step should run next? ", len(STEPS))
        session = create_session(Path.home())
        with (session / "session.log").open("x", encoding="utf-8") as log:
            return run_steps(package, release, target, start, session, log)
    except (EOFError, KeyboardInterrupt):
        print("\nStopped. No deployment command was started.")
        return 130
    except (GuidedError, OSError) as error:
        display(f"Guided installation stopped: {error}", RED, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import plistlib
import shutil
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import urlparse
from urllib.request import urlopen


class DeployError(RuntimeError):
    pass


SERVICE_LABEL = "com.torrentcore.service"
WEBUI2_LABEL = "com.torrentcore.webui2"
SERVICE_BUNDLE_ID = "com.conadv.torrentcore.service"
WEBUI2_BUNDLE_ID = "com.conadv.torrentcore.webui2"
SERVICE_APP_NAME = "TorrentCoreService.app"
WEBUI2_APP_NAME = "TorrentCoreWebUI2.app"
# The legacy Blazor WebUI is retired. Apply backs up and removes its app, LaunchAgent, and helper template; recovery
# restores them from the same backup. Its host working directory is backed up but never deleted by this tool.
LEGACY_WEBUI_LABEL = "com.torrentcore.webui"
LEGACY_WEBUI_APP_NAME = "TorrentCoreWebUI.app"
RUNTIME_SCRIPT_FILES = (
    "ManageTorrentCoreLaunchAgents.zsh", "agentstatus.zsh", "install-launch-agents.zsh",
    "lib/torrentcore-common.zsh", "torrentcore.env.example",
    "com.torrentcore.service.plist", "com.torrentcore.webui2.plist",
)
LEGACY_RUNTIME_SCRIPT_FILES = ("com.torrentcore.webui.plist",)
PRODUCT = "TorrentCoreManagedApps"
TOOL_VERSION = "3"
BACKUP_SCHEMA_VERSION = 3


class ApplyProgress:
    """Terminal-only apply progress on stderr. The reporting thread never performs deployment work."""

    WAIT_REPORT_SECONDS = 15

    def __init__(self, enabled: bool = False) -> None:
        self.enabled = enabled
        self.started = time.monotonic()
        self._step: str | None = None
        self._step_started = self.started
        self._last_report = self.started
        self._lock = threading.Lock()
        self._stop = threading.Event()
        self._worker: threading.Thread | None = None

    def __enter__(self) -> ApplyProgress:
        if self.enabled:
            self._worker = threading.Thread(target=self._run, name="apply-progress", daemon=True)
            self._worker.start()
        return self

    def __exit__(self, exc_type: Any, exc: Any, traceback: Any) -> None:
        self._stop.set()
        if self._worker is not None:
            self._worker.join()
        if exc_type is not None:
            with self._lock:
                outcome = "INTERRUPTED" if issubclass(exc_type, KeyboardInterrupt) else "FAILED"
                self._emit(f"{outcome}: {self._step or 'Apply'}; apply did not complete ({self.elapsed} seconds elapsed).")

    @property
    def elapsed(self) -> int:
        return int(time.monotonic() - self.started)

    def _emit(self, message: str) -> None:
        if self.enabled:
            try:
                print(f"[{datetime.now():%H:%M:%S}] {message}", file=sys.stderr, flush=True)
            except (OSError, ValueError):
                # A closed progress stream must not interrupt a deployment.
                self.enabled = False

    def start(self, message: str) -> None:
        with self._lock:
            self._step = message
            self._step_started = self._last_report = time.monotonic()
            self._emit(f"{message}...")

    def finish(self, message: str, *, total: bool = False) -> None:
        with self._lock:
            seconds = self.elapsed if total else int(time.monotonic() - self._step_started)
            self._emit(f"{message} ({seconds} seconds{' total' if total else ''})")
            self._step = None

    def note(self, message: str) -> None:
        with self._lock:
            self._emit(message)

    def _report_wait(self) -> None:
        with self._lock:
            now = time.monotonic()
            if self._step is not None and now - self._last_report >= self.WAIT_REPORT_SECONDS:
                self._emit(f"Still working: {self._step} - {int(now - self._step_started)} seconds elapsed")
                self._last_report = now

    def _run(self) -> None:
        while not self._stop.wait(1):
            self._report_wait()


def utc_now() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def load_json(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, json.JSONDecodeError) as error:
        raise DeployError(f"Could not read JSON file {path}: {error}") from error
    if not isinstance(value, dict):
        raise DeployError(f"Expected a JSON object: {path}")
    return value


def write_json_atomic(path: Path, value: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(f".{path.name}.new")
    temporary.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")
    os.replace(temporary, path)


def shell(command: list[str], *, check: bool = True, capture: bool = False) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, check=check, text=True, capture_output=capture)


def tree_hash(root: Path) -> str:
    digest = hashlib.sha256()
    for path in sorted(root.rglob("*"), key=lambda item: item.relative_to(root).as_posix()):
        relative = path.relative_to(root).as_posix()
        digest.update(relative.encode())
        digest.update(b"\0")
        if path.is_symlink():
            digest.update(b"L" + os.readlink(path).encode())
        elif path.is_file():
            digest.update(b"F")
            with path.open("rb") as handle:
                for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                    digest.update(chunk)
        elif path.is_dir():
            digest.update(b"D")
        digest.update(b"\0")
    return digest.hexdigest()


def file_hash(path: Path) -> str | None:
    if not path.is_file():
        return None
    return hashlib.sha256(path.read_bytes()).hexdigest()


def current_runtime() -> str:
    machine = platform.machine().lower()
    if machine != "arm64":
        raise DeployError(f"This combined release supports only Arm64; host architecture is {machine or '<unknown>'}.")
    return "osx-arm64"


def verify_package_checksums(package_root: Path) -> None:
    checksum_path = package_root / "checksums.txt"
    if not checksum_path.is_file():
        raise DeployError(f"Package checksum file is missing: {checksum_path}")
    for line_number, line in enumerate(checksum_path.read_text(encoding="utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        parts = line.split(maxsplit=1)
        if len(parts) != 2 or len(parts[0]) != 64:
            raise DeployError(f"Invalid checksum entry on line {line_number}.")
        relative_text = parts[1].strip().removeprefix("*")
        relative = Path(relative_text)
        if relative.is_absolute() or ".." in relative.parts:
            raise DeployError(f"Unsafe checksum path on line {line_number}: {relative_text}")
        path = package_root / relative
        if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != parts[0].lower():
            raise DeployError(f"Package checksum mismatch: {relative_text}")


class Context:
    def __init__(self, package_root: Path):
        self.package_root = package_root.expanduser().resolve()
        if not self.package_root.is_dir():
            raise DeployError(f"Mounted package root was not found: {self.package_root}")
        self.release = load_json(self.package_root / "release.json")
        if self.release.get("product") != PRODUCT:
            raise DeployError("release.json does not describe a combined TorrentCore managed-app package.")
        self.runtime = current_runtime()
        apps = self.release.get("managedApps")
        if not isinstance(apps, dict):
            raise DeployError("release.json has no managedApps metadata.")
        if "webUi" in apps:
            raise DeployError("release.json includes the retired legacy WebUI app; rebuild the package without it.")
        self.service_metadata = self._app_metadata(apps, "service", SERVICE_APP_NAME)
        self.webui2_metadata = self._app_metadata(apps, "webUi2", WEBUI2_APP_NAME)
        self.service_payload = self.package_root / self.service_metadata["path"]
        self.webui2_payload = self.package_root / self.webui2_metadata["path"]
        self.service_verifier = self.package_root / "Tools/verify-macos-service-app.zsh"
        self.webui2_verifier = self.package_root / "Tools/verify-macos-webui2-app.zsh"
        self.webui2_assets_verifier = self.package_root / "Tools/verify-macos-webui2-static-assets.zsh"
        self.runtime_scripts = self.package_root / "RuntimeScripts"
        self.user_home = Path.home().resolve()
        self.torrentcore_home = self.user_home / "TorrentCore"
        self.service_home = self.torrentcore_home / "Service"
        self.webui2_home = self.torrentcore_home / "WebUI2"
        self.legacy_webui_home = self.torrentcore_home / "WebUI"
        self.webui2_settings = self.webui2_home / "appsettings.json"
        self.webui2_profiles = self.webui2_home / "Config/browser-connections"
        self.logs_home = self.torrentcore_home / "Logs"
        self.env_file = self.torrentcore_home / "Scripts/torrentcore.env"
        self.deploy_home = self.torrentcore_home / ".deploy"
        self.history_home = self.deploy_home / "history"
        self.backups_home = self.torrentcore_home / ".backups"
        self.installed_path = self.deploy_home / "installed.json"
        self.apps_home = self.user_home / "Applications/TorrentCore"
        self.service_app = self.apps_home / SERVICE_APP_NAME
        self.webui2_app = self.apps_home / WEBUI2_APP_NAME
        self.legacy_webui_app = self.apps_home / LEGACY_WEBUI_APP_NAME
        launch_agents = self.user_home / "Library/LaunchAgents"
        self.service_agent = launch_agents / f"{SERVICE_LABEL}.plist"
        self.webui2_agent = launch_agents / f"{WEBUI2_LABEL}.plist"
        self.legacy_webui_agent = launch_agents / f"{LEGACY_WEBUI_LABEL}.plist"

    def _app_metadata(self, apps: dict[str, Any], key: str, expected_name: str) -> dict[str, str]:
        value = apps.get(key)
        if not isinstance(value, dict):
            raise DeployError(f"release.json has no {key} managed app.")
        relative = Path(str(value.get("path", "")))
        if relative.is_absolute() or ".." in relative.parts or relative.name != expected_name:
            raise DeployError(f"Unsafe {key} payload path in release.json.")
        if value.get("runtime") != self.runtime:
            raise DeployError(f"The {key} payload runtime does not match this host.")
        version, build = str(value.get("version", "")).strip(), str(value.get("build", "")).strip()
        if not version or not build:
            raise DeployError(f"release.json has no version and build for the {key} managed app.")
        return {"path": relative.as_posix(), "sha256": str(value.get("sha256", "")), "version": version, "build": build}


def verify_app_payload(payload: Path, metadata: dict[str, str], verifier: Path, label: str) -> None:
    if not payload.is_dir():
        raise DeployError(f"{label} payload was not found: {payload}")
    observed = tree_hash(payload).lower()
    if not metadata["sha256"] or observed != metadata["sha256"].lower():
        raise DeployError(f"{label} payload checksum mismatch.")
    if not os.access(verifier, os.X_OK):
        raise DeployError(f"Packaged {label} verifier is missing or not executable: {verifier}")
    result = shell([str(verifier), "--bundle", str(payload), "--require-signed"], check=False, capture=True)
    if result.returncode != 0:
        raise DeployError(f"Packaged {label} verification failed: {result.stderr.strip() or result.stdout.strip()}")


def verify_source(ctx: Context) -> None:
    verify_package_checksums(ctx.package_root)
    verify_app_payload(ctx.service_payload, ctx.service_metadata, ctx.service_verifier, "Service app")
    verify_app_payload(ctx.webui2_payload, ctx.webui2_metadata, ctx.webui2_verifier, "WebUI2 app")
    if not os.access(ctx.webui2_assets_verifier, os.X_OK):
        raise DeployError("Packaged WebUI2 static-assets verifier is missing or not executable.")
    verify_runtime_scripts(ctx)
    if any(ctx.package_root.rglob(LEGACY_WEBUI_APP_NAME)):
        raise DeployError("The package contains the retired legacy TorrentCoreWebUI.app.")
    if any(ctx.package_root.rglob("browser-connections")):
        raise DeployError("The package contains machine-local WebUI2 browser connection profiles.")


def verify_runtime_scripts(ctx: Context) -> None:
    expected = set(RUNTIME_SCRIPT_FILES)
    if not ctx.runtime_scripts.is_dir() or ctx.runtime_scripts.is_symlink():
        raise DeployError("Release is missing the RuntimeScripts helper payload.")
    found: set[str] = set()
    for path in ctx.runtime_scripts.rglob("*"):
        if path.is_symlink():
            raise DeployError(f"RuntimeScripts contains a symbolic link: {path}")
        if path.is_file():
            found.add(path.relative_to(ctx.runtime_scripts).as_posix())
    if found != expected:
        raise DeployError(f"RuntimeScripts files do not match the supported helper set: missing {sorted(expected - found)}, unexpected {sorted(found - expected)}")
    for name in ("ManageTorrentCoreLaunchAgents.zsh", "agentstatus.zsh", "install-launch-agents.zsh"):
        if not os.access(ctx.runtime_scripts / name, os.X_OK):
            raise DeployError(f"Packaged helper is not executable: {name}")


def verify_target_structure(ctx: Context) -> None:
    if not ctx.torrentcore_home.is_dir() or not ctx.service_home.is_dir():
        raise DeployError("Existing ~/TorrentCore and ~/TorrentCore/Service directories are required for this upgrade.")


def read_version(path: Path) -> str:
    if not path.is_file():
        return "not recorded"
    try:
        value = load_json(path)
        return f"{value.get('version', 'unknown')} ({value.get('build', 'unknown')})"
    except DeployError:
        return "unreadable"


def legacy_webui_present(ctx: Context) -> bool:
    return ctx.legacy_webui_app.exists() or ctx.legacy_webui_agent.exists() or any(
        target.exists() for _, target in legacy_helper_targets(ctx))


def print_plan(ctx: Context, *, dry_run: bool) -> None:
    verify_source(ctx)
    verify_target_structure(ctx)
    print("TorrentCore Combined Managed-App Deployment Plan")
    print(f"Release:             {ctx.release['releaseId']}")
    print(f"Installation:        {ctx.release.get('installation', 'unspecified')}")
    print(f"Runtime:             {ctx.runtime}")
    print(f"Service version:     {read_version(ctx.service_home / 'version.json')}")
    print(f"WebUI2 version:      {read_version(ctx.webui2_home / 'version.json')}")
    print(f"Service app target:  {ctx.service_app}")
    print(f"WebUI2 app target:   {ctx.webui2_app}")
    print(f"Service files:       {ctx.service_home}")
    print(f"WebUI2 files:        {ctx.webui2_home}")
    print(f"Browser profiles:    {ctx.webui2_profiles} (preserved)")
    print(f"Runtime helpers:     {ctx.torrentcore_home / 'Scripts'} (existing torrentcore.env preserved)")
    print(f"Environment file:    {ctx.env_file}")
    print(f"Deployment state:    {ctx.deploy_home}")
    print(f"Backups:             {ctx.backups_home}")
    print(f"Service LaunchAgent: {ctx.service_agent}")
    print(f"WebUI2 LaunchAgent:  {ctx.webui2_agent}")
    if legacy_webui_present(ctx):
        print(f"Legacy WebUI:        present; app {ctx.legacy_webui_app} and LaunchAgent {ctx.legacy_webui_agent} will be retired")
        if ctx.legacy_webui_home.exists():
            print(f"Legacy WebUI files:  {ctx.legacy_webui_home} (backed up and left in place)")
    else:
        print("Legacy WebUI:        not installed")
    print("\nPlanned actions:")
    print("  1. Reverify both signed Arm64 app bundles, runtime helpers, and all package checksums.")
    print("  2. Back up both apps, working directories, LaunchAgents, runtime helpers, deployment state, and any legacy WebUI install.")
    print("  3. Stop the WebUI2, legacy WebUI, and Service LaunchAgents only after payload preflight.")
    print("  4. Stage, verify, and atomically replace both managed apps; install versioned runtime helpers.")
    print("  5. Retire the legacy WebUI: remove its LaunchAgent, app bundle, and helper template (working directory kept).")
    print("  6. Preserve WebUI2 appsettings and browser profiles and torrentcore.env byte-for-byte.")
    print("  7. Install LaunchAgents and verify Service health/version, the WebUI2 endpoint, and legacy WebUI removal.")
    print("Dry-run only. Nothing was changed." if dry_run else "Plan only. Nothing was changed.")


def archive_directory(source: Path, archive: Path) -> bool:
    if not source.exists():
        return False
    if not source.is_dir() or source.is_symlink():
        raise DeployError(f"Backup source is not a directory: {source}")
    archive.parent.mkdir(parents=True, exist_ok=True)
    result = shell(["/usr/bin/ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(source), str(archive)], check=False, capture=True)
    if result.returncode != 0 or not archive.is_file():
        raise DeployError(f"Could not archive {source}: {result.stderr.strip() or result.stdout.strip()}")
    return True


def runtime_helper_targets(ctx: Context) -> list[tuple[str, Path, Path]]:
    return [(relative, ctx.runtime_scripts / relative, ctx.torrentcore_home / "Scripts" / relative)
            for relative in RUNTIME_SCRIPT_FILES]


def legacy_helper_targets(ctx: Context) -> list[tuple[str, Path]]:
    return [(relative, ctx.torrentcore_home / "Scripts" / relative) for relative in LEGACY_RUNTIME_SCRIPT_FILES]


def profile_hash(path: Path) -> str | None:
    if not path.exists():
        return None
    if not path.is_dir() or path.is_symlink():
        raise DeployError(f"Browser profile path is not a directory: {path}")
    if not any(path.iterdir()):
        return None
    return tree_hash(path)


def save_regular_file(source: Path, target: Path) -> None:
    if source.exists() and (not source.is_file() or source.is_symlink()):
        raise DeployError(f"Existing file is not a regular file: {source}")
    if source.is_file():
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)


def create_backup(ctx: Context, progress: ApplyProgress | None = None) -> tuple[Path, dict[str, Any]]:
    progress = progress or ApplyProgress()
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = ctx.backups_home / f"{stamp}-{ctx.release['releaseId']}"
    if backup.exists():
        raise DeployError(f"Backup path already exists: {backup}")
    backup.mkdir(parents=True)
    entries = {
        "serviceAppExisted": ctx.service_app.is_dir(),
        "webUi2AppExisted": ctx.webui2_app.is_dir(),
        "serviceDirectoryExisted": ctx.service_home.is_dir(),
        "webUi2DirectoryExisted": ctx.webui2_home.is_dir(),
        "serviceLaunchAgentExisted": ctx.service_agent.is_file(),
        "webUi2LaunchAgentExisted": ctx.webui2_agent.is_file(),
        "webUi2SettingsSha256": file_hash(ctx.webui2_settings),
        "webUi2ProfilesSha256": profile_hash(ctx.webui2_profiles),
        "environmentSha256": file_hash(ctx.env_file),
        "runtimeScriptExisted": {relative: target.is_file() for relative, _, target in runtime_helper_targets(ctx)},
        "legacyWebUiAppExisted": ctx.legacy_webui_app.is_dir(),
        "legacyWebUiDirectoryExisted": ctx.legacy_webui_home.is_dir(),
        "legacyWebUiLaunchAgentExisted": ctx.legacy_webui_agent.is_file(),
        "legacyRuntimeScriptExisted": {relative: target.is_file() for relative, target in legacy_helper_targets(ctx)},
    }
    progress.note(f"Backup folder: {backup}")
    for source, name in ((ctx.service_app, f"{SERVICE_APP_NAME}.zip"), (ctx.webui2_app, f"{WEBUI2_APP_NAME}.zip"),
                         (ctx.legacy_webui_app, f"{LEGACY_WEBUI_APP_NAME}.zip"), (ctx.service_home, "Service.zip"),
                         (ctx.webui2_home, "WebUI2.zip"), (ctx.legacy_webui_home, "WebUI.zip")):
        if source.exists():
            progress.start(f"Backing up {source}")
            archive_directory(source, backup / name)
            progress.finish(f"Backed up {source}")
        else:
            progress.note(f"Skipped backup of {source}: not present")
    progress.start("Backing up LaunchAgents, runtime helpers, torrentcore.env, and deployment state")
    for relative, _, target in runtime_helper_targets(ctx):
        save_regular_file(target, backup / "RuntimeScripts" / relative)
    for relative, target in legacy_helper_targets(ctx):
        save_regular_file(target, backup / "RuntimeScripts" / relative)
    for agent in (ctx.service_agent, ctx.webui2_agent, ctx.legacy_webui_agent):
        save_regular_file(agent, backup / "LaunchAgents" / agent.name)
    save_regular_file(ctx.env_file, backup / "Scripts/torrentcore.env")
    save_regular_file(ctx.installed_path, backup / ".deploy/installed.before.json")
    metadata = {"schemaVersion": BACKUP_SCHEMA_VERSION, "product": PRODUCT, "releaseId": ctx.release["releaseId"],
                "createdAtUtc": utc_now(), "home": str(ctx.user_home), "backupRoot": str(backup), **entries}
    write_json_atomic(backup / "backup.json", metadata)
    progress.finish("Backed up LaunchAgents, runtime helpers, torrentcore.env, and deployment state")
    return backup, metadata


def launchctl_domain() -> str:
    return f"gui/{os.getuid()}"


def stop_agent(label: str) -> bool:
    """Stops a LaunchAgent. Returns False when it was not loaded."""
    result = shell(["launchctl", "bootout", f"{launchctl_domain()}/{label}"], check=False, capture=True)
    if result.returncode != 0:
        detail = (result.stderr + result.stdout).lower()
        if not any(text in detail for text in ("could not find service", "service not found", "no such process")):
            raise DeployError(f"Could not stop {label}: {result.stderr.strip() or result.stdout.strip()}")
        return False
    return True


def agent_loaded(label: str) -> bool:
    return shell(["launchctl", "print", f"{launchctl_domain()}/{label}"], check=False, capture=True).returncode == 0


def agent_pid(label: str) -> int | None:
    result = shell(["launchctl", "print", f"{launchctl_domain()}/{label}"], check=False, capture=True)
    if result.returncode != 0:
        return None
    for line in result.stdout.splitlines():
        name, separator, value = line.strip().partition(" = ")
        if separator and name == "pid" and value.strip().isdigit():
            return int(value.strip())
    return None


def run_process_query(command: list[str], description: str) -> list[str]:
    """Runs lsof, pgrep, or ps; exit code 1 means nothing matched."""
    try:
        result = shell(command, check=False, capture=True)
    except OSError as error:
        raise DeployError(f"{description} could not start: {error}") from error
    if result.returncode not in (0, 1):
        detail = result.stderr.strip() or result.stdout.strip() or f"exit code {result.returncode}"
        raise DeployError(f"{description} failed: {detail}")
    return [line.strip() for line in result.stdout.splitlines() if line.strip()]


def tcp_listener_pids(port: int) -> set[int]:
    lines = run_process_query(["lsof", "-nP", f"-iTCP:{port}", "-sTCP:LISTEN", "-t"], f"lsof for TCP port {port}")
    return {int(line) for line in lines if line.isdigit()}


def process_tree_pids(root_pid: int) -> set[int]:
    seen = {root_pid}
    pending = [root_pid]
    while pending:
        pid = pending.pop()
        for line in run_process_query(["pgrep", "-P", str(pid)], f"pgrep for child processes of PID {pid}"):
            if line.isdigit() and int(line) not in seen:
                seen.add(int(line))
                pending.append(int(line))
    return seen


def process_command(pid: int) -> str:
    lines = run_process_query(["ps", "-o", "command=", "-p", str(pid)], f"ps for PID {pid}")
    return lines[0] if lines else "<exited>"


def evaluate_port_owner(name: str, port: int, tracked_pid: int, listener_pids: set[int], tracked_tree: set[int],
                        command_for: Any) -> tuple[str, str]:
    if not listener_pids:
        return "not-listening", f"{name}: nothing this user can see is listening on TCP port {port}."
    foreign = sorted(listener_pids - tracked_tree)
    if not foreign:
        return "passed", f"{name}: TCP port {port} belongs to the launchd-tracked process {tracked_pid} or its child."
    holders = "; ".join(f"PID {pid} ({command_for(pid)})" for pid in foreign)
    return ("failed", f"{name}: TCP port {port} is held by {holders}, not by the launchd-tracked process "
            f"{tracked_pid}. A copy is running outside launchd; review that process before stopping it.")


def verify_port_owner(name: str, label: str, base_url: str) -> None:
    # A copy started outside launchd keeps the port, so the health check passes against it while every later launchd
    # start fails to bind. The port must belong to the launchd-tracked launcher or its child.
    port = urlparse(base_url).port
    if port is None:
        raise DeployError(f"{name} URL {base_url} has no port to check.")
    tracked_pid = agent_pid(label)
    if tracked_pid is None:
        raise DeployError(f"{name} LaunchAgent {label} has no running process to compare with TCP port {port}.")
    listeners = tcp_listener_pids(port)
    tree = process_tree_pids(tracked_pid) if listeners else {tracked_pid}
    status, message = evaluate_port_owner(name, port, tracked_pid, listeners, tree, process_command)
    if status != "passed":
        raise DeployError(message)


def stage_app(payload: Path, target: Path, verifier: Path, history_id: str) -> Path:
    target.parent.mkdir(parents=True, exist_ok=True)
    staging = target.parent / f".{target.name}.{history_id}.staging"
    if staging.exists():
        raise DeployError(f"App staging path already exists: {staging}")
    shell(["/usr/bin/ditto", str(payload), str(staging)])
    result = shell([str(verifier), "--bundle", str(staging), "--require-signed"], check=False, capture=True)
    if result.returncode != 0:
        shutil.rmtree(staging, ignore_errors=True)
        raise DeployError(f"Staged app verification failed: {result.stderr.strip() or result.stdout.strip()}")
    return staging


def replace_staged_apps(ctx: Context, service_staging: Path, webui2_staging: Path, history_id: str) -> list[Path]:
    pairs = [(ctx.service_app, service_staging), (ctx.webui2_app, webui2_staging)]
    retired: list[Path] = []
    changed: list[tuple[Path, Path | None]] = []
    try:
        for target, staging in pairs:
            previous = target.parent / f".{target.name}.{history_id}.previous"
            if previous.exists():
                raise DeployError(f"App retirement path already exists: {previous}")
            old_path: Path | None = None
            if target.exists():
                os.replace(target, previous)
                retired.append(previous)
                old_path = previous
            changed.append((target, old_path))
            os.replace(staging, target)
    except Exception:
        for target, previous in reversed(changed):
            if target.exists():
                shutil.rmtree(target)
            if previous is not None:
                os.replace(previous, target)
        raise
    return retired


def retire_legacy_webui(ctx: Context, history_id: str) -> list[Path]:
    """Remove the stopped legacy WebUI LaunchAgent, app, and helper template. Returns app paths to delete on success."""
    retired: list[Path] = []
    if ctx.legacy_webui_agent.exists():
        if not ctx.legacy_webui_agent.is_file() or ctx.legacy_webui_agent.is_symlink():
            raise DeployError(f"Legacy WebUI LaunchAgent is not a regular file: {ctx.legacy_webui_agent}")
        ctx.legacy_webui_agent.unlink()
    if ctx.legacy_webui_app.exists():
        previous = ctx.legacy_webui_app.parent / f".{ctx.legacy_webui_app.name}.{history_id}.previous"
        if previous.exists():
            raise DeployError(f"App retirement path already exists: {previous}")
        os.replace(ctx.legacy_webui_app, previous)
        retired.append(previous)
    for _, target in legacy_helper_targets(ctx):
        target.unlink(missing_ok=True)
    return retired


def install_runtime_helpers(ctx: Context, history_id: str) -> None:
    for _, source, target in runtime_helper_targets(ctx):
        target.parent.mkdir(parents=True, exist_ok=True)
        staging = target.with_name(f".{target.name}.{history_id}.staging")
        if staging.exists():
            raise DeployError(f"Runtime helper staging path already exists: {staging}")
        try:
            shutil.copy2(source, staging)
            if file_hash(source) != file_hash(staging):
                raise DeployError(f"Runtime helper staging checksum mismatch: {source.name}")
            os.replace(staging, target)
        finally:
            staging.unlink(missing_ok=True)


def verify_runtime_helpers_installed(ctx: Context) -> None:
    for _, source, target in runtime_helper_targets(ctx):
        if file_hash(source) != file_hash(target):
            raise DeployError(f"Installed runtime helper differs from the package: {target}")


def configured_url(ctx: Context, variable: str, default: str) -> str:
    if not ctx.env_file.is_file():
        value = default
    else:
        command = f"source {str(ctx.env_file)!r}; print -r -- ${{{variable}:-{default}}}"
        result = shell(["zsh", "-c", command], check=False, capture=True)
        if result.returncode != 0 or not result.stdout.strip():
            raise DeployError(f"Could not read {variable} from {ctx.env_file}.")
        value = result.stdout.strip().split(";")[0].strip()
    return value.rstrip("/").replace("0.0.0.0", "127.0.0.1").replace("localhost", "127.0.0.1")


def wait_for_json(url: str, timeout_seconds: int = 45) -> dict[str, Any]:
    deadline = time.monotonic() + timeout_seconds
    last_error = "no response"
    while time.monotonic() < deadline:
        try:
            with urlopen(url, timeout=3) as response:
                value = json.loads(response.read().decode())
                if isinstance(value, dict):
                    return value
        except (OSError, URLError, json.JSONDecodeError) as error:
            last_error = str(error)
        time.sleep(1)
    raise DeployError(f"Service did not respond at {url}: {last_error}")


SETTLED_VPN_PHASES = ("Disabled", "Ready", "Degraded")
# The Service passes through these after a start: it confirms the VPN, then loads its torrents into the engine.
STARTING_VPN_PHASES = ("Checking", "Activating")
VPN_SETTLE_TIMEOUT_SECONDS = 120


def wait_for_settled_vpn_phase(host_status_url: str, host: dict[str, Any],
                               timeout_seconds: int = VPN_SETTLE_TIMEOUT_SECONDS) -> dict[str, Any]:
    """Reads the host status again while the Service is still starting, up to the timeout, then checks its VPN state."""
    deadline = time.monotonic() + timeout_seconds
    phase = str(host.get("vpnConnectionPhase", ""))
    while phase in STARTING_VPN_PHASES and time.monotonic() < deadline:
        time.sleep(2)
        host = wait_for_json(host_status_url)
        phase = str(host.get("vpnConnectionPhase", ""))
    if phase in STARTING_VPN_PHASES:
        raise DeployError(f"Running Service was still starting after {timeout_seconds} seconds: VPN state {phase}")
    if phase not in SETTLED_VPN_PHASES:
        raise DeployError(f"Running Service reported an unexpected VPN state: {phase or '<missing>'}")
    return host


def wait_for_webui(url: str, timeout_seconds: int = 45) -> None:
    deadline = time.monotonic() + timeout_seconds
    last_error = "no response"
    while time.monotonic() < deadline:
        try:
            with urlopen(url + "/", timeout=3) as response:
                body = response.read()
                if response.status == 200 and body:
                    return
        except (OSError, HTTPError, URLError) as error:
            last_error = str(error)
        time.sleep(1)
    raise DeployError(f"WebUI2 did not respond at {url}/: {last_error}")


def verify_agent(path: Path, program: Path, bundle_id: str, working: Path, label: str) -> None:
    if not path.is_file():
        raise DeployError(f"{label} LaunchAgent is missing: {path}")
    with path.open("rb") as handle:
        value = plistlib.load(handle)
    if value.get("Label") != path.stem:
        raise DeployError(f"{label} LaunchAgent label is incorrect.")
    if value.get("ProgramArguments") != [str(program)]:
        raise DeployError(f"{label} LaunchAgent does not use the installed app launcher.")
    if value.get("AssociatedBundleIdentifiers") != [bundle_id] or value.get("WorkingDirectory") != str(working):
        raise DeployError(f"{label} LaunchAgent bundle association or working directory is incorrect.")


def verify_legacy_webui_retired(ctx: Context) -> None:
    if ctx.legacy_webui_agent.exists():
        raise DeployError(f"Retired legacy WebUI LaunchAgent is still installed: {ctx.legacy_webui_agent}")
    if ctx.legacy_webui_app.exists():
        raise DeployError(f"Retired legacy WebUI app is still installed: {ctx.legacy_webui_app}")
    if agent_loaded(LEGACY_WEBUI_LABEL):
        raise DeployError(f"Retired legacy WebUI LaunchAgent {LEGACY_WEBUI_LABEL} is still loaded.")


def verify_installed(ctx: Context, *, require_snapshot: bool, check_webui2_state: bool = False,
                     expected_settings_hash: str | None = None,
                     expected_profiles_hash: str | None = None,
                     expected_environment_hash: str | None = None,
                     progress: ApplyProgress | None = None) -> dict[str, Any]:
    progress = progress or ApplyProgress()
    for verifier, app, label in ((ctx.service_verifier, ctx.service_app, "Service"),
                                 (ctx.webui2_verifier, ctx.webui2_app, "WebUI2")):
        progress.start(f"Checking the installed {label} app signature")
        result = shell([str(verifier), "--bundle", str(app), "--require-signed"], check=False, capture=True)
        if result.returncode != 0:
            raise DeployError(f"Installed {label} app verification failed: {result.stderr.strip() or result.stdout.strip()}")
        progress.finish(f"Installed {label} app signature checked")
    progress.start("Checking LaunchAgents, runtime helpers, and legacy WebUI removal")
    verify_agent(ctx.service_agent, ctx.service_app / "Contents/MacOS/TorrentCoreService", SERVICE_BUNDLE_ID, ctx.service_home, "Service")
    verify_agent(ctx.webui2_agent, ctx.webui2_app / "Contents/MacOS/TorrentCoreWebUI2", WEBUI2_BUNDLE_ID, ctx.webui2_home, "WebUI2")
    verify_runtime_helpers_installed(ctx)
    verify_legacy_webui_retired(ctx)
    progress.finish("LaunchAgents, runtime helpers, and legacy WebUI removal checked")
    if check_webui2_state:
        progress.start("Checking that WebUI2 settings, browser profiles, and torrentcore.env are unchanged")
    if check_webui2_state and expected_settings_hash is not None and expected_settings_hash != file_hash(ctx.webui2_settings):
        raise DeployError("WebUI2 appsettings.json changed during deployment.")
    if check_webui2_state and expected_profiles_hash != profile_hash(ctx.webui2_profiles):
        raise DeployError("WebUI2 browser profiles changed during deployment.")
    if check_webui2_state and expected_environment_hash != file_hash(ctx.env_file):
        raise DeployError("Scripts/torrentcore.env changed during deployment.")
    if check_webui2_state:
        progress.finish("WebUI2 settings, browser profiles, and torrentcore.env are unchanged")
    service_url = configured_url(ctx, "TORRENTCORE_SERVICE_URLS", "http://0.0.0.0:7033")
    progress.start(f"Waiting for Service health at {service_url}/api/health")
    health = wait_for_json(service_url + "/api/health")
    if health.get("status") != "ok":
        raise DeployError(f"Service health is not ok: {health.get('status')}")
    progress.finish("Service health is ok")
    progress.start("Checking the running Service version and VPN state")
    host = wait_for_json(service_url + "/api/host/status")
    if str(host.get("serviceVersion")) != ctx.service_metadata["version"]:
        raise DeployError(f"Running Service version {host.get('serviceVersion')} does not match the package Service "
                          f"version {ctx.service_metadata['version']}.")
    host = wait_for_settled_vpn_phase(service_url + "/api/host/status", host)
    phase = str(host.get("vpnConnectionPhase", ""))
    progress.finish(f"Service version {host.get('serviceVersion')} is running; VPN {phase}")
    progress.start("Checking that the Service port belongs to its LaunchAgent")
    verify_port_owner("Service", SERVICE_LABEL, service_url)
    progress.finish("Service port belongs to its LaunchAgent")
    webui2_url = configured_url(ctx, "TORRENTCORE_WEBUI2_URLS", "http://0.0.0.0:7510")
    progress.start(f"Waiting for WebUI2 at {webui2_url}/")
    wait_for_webui(webui2_url)
    progress.finish("WebUI2 responded")
    progress.start("Checking that the WebUI2 port belongs to its LaunchAgent")
    verify_port_owner("WebUI2", WEBUI2_LABEL, webui2_url)
    progress.finish("WebUI2 port belongs to its LaunchAgent")
    if require_snapshot and load_json(ctx.installed_path).get("releaseId") != ctx.release.get("releaseId"):
        raise DeployError("Installed deployment record does not match this release.")
    return {"health": "ok", "vpnConnectionPhase": phase, "serviceBaseUrl": service_url, "webUi2BaseUrl": webui2_url}


def apply(ctx: Context, *, confirm: bool, dry_run: bool) -> None:
    if dry_run:
        print_plan(ctx, dry_run=True)
        return
    if not confirm:
        raise DeployError("A real apply requires --confirm after reviewing dry-run.")
    if os.geteuid() == 0:
        raise DeployError("Run the installer as the target user, not with sudo or as root.")
    with ApplyProgress(enabled=True) as progress:
        _apply_confirmed(ctx, progress)


def _apply_confirmed(ctx: Context, progress: ApplyProgress) -> None:
    progress.note(f"Applying {ctx.release['releaseId']}")
    progress.start("Checking the package: checksums, both signed apps, and runtime helpers")
    verify_source(ctx)
    verify_target_structure(ctx)
    progress.finish("Package checked")
    settings_before = file_hash(ctx.webui2_settings)
    profiles_before = profile_hash(ctx.webui2_profiles)
    environment_before = file_hash(ctx.env_file)
    history_id = datetime.now().strftime("%Y%m%d-%H%M%S") + f"_{ctx.release['releaseId']}_apply"
    backup, backup_metadata = create_backup(ctx, progress)
    history_path = ctx.history_home / f"{history_id}.json"
    history = {"schemaVersion": BACKUP_SCHEMA_VERSION, "toolVersion": TOOL_VERSION, "action": "apply", "status": "applying", "historyId": history_id, "releaseId": ctx.release["releaseId"], "startedAtUtc": utc_now(), "home": str(ctx.user_home), "backupRoot": str(backup), "backup": backup_metadata}
    write_json_atomic(history_path, history)
    progress.note(f"Apply history: {history_path}")
    service_staging: Path | None = None
    webui2_staging: Path | None = None
    retired: list[Path] = []
    try:
        progress.start(f"Staging and checking {SERVICE_APP_NAME}")
        service_staging = stage_app(ctx.service_payload, ctx.service_app, ctx.service_verifier, history_id)
        progress.finish(f"{SERVICE_APP_NAME} staged and checked")
        progress.start(f"Staging and checking {WEBUI2_APP_NAME}")
        webui2_staging = stage_app(ctx.webui2_payload, ctx.webui2_app, ctx.webui2_verifier, history_id)
        progress.finish(f"{WEBUI2_APP_NAME} staged and checked")
        for label in (WEBUI2_LABEL, LEGACY_WEBUI_LABEL, SERVICE_LABEL):
            progress.start(f"Stopping {label}")
            stopped = stop_agent(label)
            progress.finish(f"Stopped {label}" if stopped else f"{label} was not loaded; nothing to stop")
        progress.start("Replacing both managed apps")
        retired = replace_staged_apps(ctx, service_staging, webui2_staging, history_id)
        service_staging = webui2_staging = None
        progress.finish("Both managed apps replaced; the previous apps are kept until verification passes")
        if legacy_webui_present(ctx):
            progress.start("Retiring the legacy WebUI LaunchAgent, app, and helper template")
            retired.extend(retire_legacy_webui(ctx, history_id))
            progress.finish("Legacy WebUI retired")
        else:
            progress.note("Skipped legacy WebUI retirement: not installed")
        progress.start(f"Installing runtime helpers in {ctx.torrentcore_home / 'Scripts'}")
        install_runtime_helpers(ctx, history_id)
        progress.finish("Runtime helpers installed")
        for app in (ctx.service_app, ctx.webui2_app):
            installer = app / "Contents/Resources/Deployment/install.zsh"
            progress.start(f"Running the {app.name} installer: LaunchAgent install, bootstrap, and start")
            result = shell([str(installer), str(app)], check=False, capture=True)
            if result.returncode != 0:
                raise DeployError(f"{app.name} installer failed: {result.stderr.strip() or result.stdout.strip()}")
            progress.finish(f"{app.name} installer finished; start-up is checked below")
        verification = verify_installed(ctx, require_snapshot=False, check_webui2_state=True,
            expected_settings_hash=settings_before, expected_profiles_hash=profiles_before,
            expected_environment_hash=environment_before, progress=progress)
        if retired:
            progress.start("Removing the previous apps")
            for path in retired:
                shutil.rmtree(path)
            progress.finish("Previous apps removed")
    except Exception as error:
        for staging in (service_staging, webui2_staging):
            if staging is not None:
                shutil.rmtree(staging, ignore_errors=True)
        history.update(status="failed", completedAtUtc=utc_now(), error=str(error))
        write_json_atomic(history_path, history)
        raise DeployError(f"Installation failed. Manual recovery material is at {backup}; history: {history_path}: {error}") from error

    progress.start("Recording installed state and apply history")
    installed = {"schemaVersion": BACKUP_SCHEMA_VERSION, "product": PRODUCT, "releaseId": ctx.release["releaseId"],
                 "serviceVersion": ctx.service_metadata["version"], "serviceBuild": ctx.service_metadata["build"],
                 "webUi2Version": ctx.webui2_metadata["version"], "webUi2Build": ctx.webui2_metadata["build"],
                 "gitSha": ctx.release["gitSha"],
                 "runtime": ctx.runtime, "serviceAppPath": str(ctx.service_app), "serviceHome": str(ctx.service_home),
                 "webUi2AppPath": str(ctx.webui2_app), "webUi2Home": str(ctx.webui2_home),
                 "webUi2LaunchAgentPath": str(ctx.webui2_agent),
                 "webUi2SettingsSha256": file_hash(ctx.webui2_settings),
                 "webUi2ProfilesSha256": profile_hash(ctx.webui2_profiles),
                 "runtimeScripts": {relative: file_hash(target) for relative, _, target in runtime_helper_targets(ctx)},
                 "legacyWebUiRetired": True, "backupRoot": str(backup), "installedAtUtc": utc_now()}
    write_json_atomic(ctx.installed_path, installed)
    history.update(status="applied", completedAtUtc=utc_now(), verification=verification)
    write_json_atomic(history_path, history)
    progress.finish("Installed state and apply history recorded")
    progress.finish("Apply completed. Next: run ./verify.zsh", total=True)
    print("TorrentCore Service and WebUI2 installation completed.")
    print(f"Service app: {ctx.service_app}\nWebUI2 app:  {ctx.webui2_app}")
    if backup_metadata["legacyWebUiAppExisted"] or backup_metadata["legacyWebUiLaunchAgentExisted"]:
        print("Legacy WebUI: LaunchAgent and app removed (backed up).")
    if ctx.legacy_webui_home.exists():
        print(f"Legacy WebUI files remain at {ctx.legacy_webui_home}; delete them manually when no longer needed.")
    print(f"Backup:     {backup}\nHistory:    {history_path}")


def backup(ctx: Context) -> None:
    if os.geteuid() == 0:
        raise DeployError("Run the backup as the target user, not with sudo or as root.")
    verify_source(ctx)
    verify_target_structure(ctx)
    backup_path, metadata = create_backup(ctx)
    history_id = datetime.now().strftime("%Y%m%d-%H%M%S") + f"_{ctx.release['releaseId']}_backup"
    history_path = ctx.history_home / f"{history_id}.json"
    write_json_atomic(history_path, {
        "schemaVersion": BACKUP_SCHEMA_VERSION,
        "toolVersion": TOOL_VERSION,
        "action": "backup",
        "status": "backedUp",
        "historyId": history_id,
        "releaseId": ctx.release["releaseId"],
        "completedAtUtc": utc_now(),
        "home": str(ctx.user_home),
        "backupRoot": str(backup_path),
        "backup": metadata,
    })
    print("TorrentCore Service and WebUI2 backup completed.")
    print(f"Backup:  {backup_path}")
    print(f"History: {history_path}")


def require_bool(metadata: dict[str, Any], key: str) -> bool:
    value = metadata.get(key)
    if not isinstance(value, bool):
        raise DeployError(f"Recovery backup lacks {key} state.")
    return value


def require_inventory(metadata: dict[str, Any], key: str, names: tuple[str, ...]) -> dict[str, bool]:
    value = metadata.get(key)
    if not isinstance(value, dict) or set(value) != set(names) or any(not isinstance(item, bool) for item in value.values()):
        raise DeployError(f"Recovery backup lacks a valid {key} inventory.")
    return value


def rollback_plan(ctx: Context, history_path: Path) -> tuple[dict[str, Any], Path, dict[str, Any]]:
    history = load_json(history_path)
    if history.get("action") != "apply" or history.get("status") not in {"applied", "applying", "failed"}:
        raise DeployError("Recovery history must be a combined apply or failed-apply record.")
    if history.get("releaseId") != ctx.release.get("releaseId"):
        raise DeployError("Recovery history requires the same mounted release package that created it.")
    if Path(str(history.get("home", ""))) != ctx.user_home:
        raise DeployError("Recovery history belongs to a different user home.")
    backup = Path(str(history.get("backupRoot", "")))
    metadata = load_json(backup / "backup.json")
    if metadata.get("releaseId") != history.get("releaseId") or metadata.get("product") != PRODUCT:
        raise DeployError("Recovery backup and apply history do not match.")
    if any(key not in metadata for key in ("webUi2SettingsSha256", "webUi2ProfilesSha256", "environmentSha256")):
        raise DeployError("Recovery backup lacks WebUI2 machine-local state hashes.")
    archives = (("serviceAppExisted", f"{SERVICE_APP_NAME}.zip"), ("webUi2AppExisted", f"{WEBUI2_APP_NAME}.zip"),
                ("legacyWebUiAppExisted", f"{LEGACY_WEBUI_APP_NAME}.zip"), ("serviceDirectoryExisted", "Service.zip"),
                ("webUi2DirectoryExisted", "WebUI2.zip"), ("legacyWebUiDirectoryExisted", "WebUI.zip"))
    for key, archive_name in archives:
        if require_bool(metadata, key) and not (backup / archive_name).is_file():
            raise DeployError(f"Recovery backup lacks {archive_name}.")
    for key, agent in (("serviceLaunchAgentExisted", ctx.service_agent), ("webUi2LaunchAgentExisted", ctx.webui2_agent),
                       ("legacyWebUiLaunchAgentExisted", ctx.legacy_webui_agent)):
        if require_bool(metadata, key) and not (backup / "LaunchAgents" / agent.name).is_file():
            raise DeployError(f"Recovery backup lacks the prior {agent.name} LaunchAgent.")
    helpers = {**require_inventory(metadata, "runtimeScriptExisted", RUNTIME_SCRIPT_FILES),
               **require_inventory(metadata, "legacyRuntimeScriptExisted", LEGACY_RUNTIME_SCRIPT_FILES)}
    for relative, existed in helpers.items():
        if existed and not (backup / "RuntimeScripts" / relative).is_file():
            raise DeployError(f"Recovery backup lacks runtime helper: {relative}")
    if metadata.get("environmentSha256") is not None and not (backup / "Scripts/torrentcore.env").is_file():
        raise DeployError("Recovery backup lacks the prior torrentcore.env file.")
    return history, backup, metadata


def restore_helper(saved: Path, target: Path, existed: bool, relative: str) -> None:
    if existed:
        if not saved.is_file():
            raise DeployError(f"Recovery backup lacks runtime helper: {relative}")
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(saved, target)
        if file_hash(saved) != file_hash(target):
            raise DeployError(f"Runtime helper did not restore: {relative}")
    else:
        target.unlink(missing_ok=True)


def rollback(ctx: Context, history_path: Path, *, confirm: bool, dry_run: bool) -> None:
    history, backup, metadata = rollback_plan(ctx, history_path)
    print("TorrentCore Combined Manual-Recovery Plan")
    print(f"Apply history: {history_path}\nBackup:        {backup}\nService app:   {ctx.service_app}\nWebUI2 app:    {ctx.webui2_app}")
    print("Both apps, working directories, LaunchAgents, and prior runtime helpers will be restored from the same backup.")
    if metadata.get("legacyWebUiAppExisted") or metadata.get("legacyWebUiLaunchAgentExisted"):
        print(f"The retired legacy WebUI app and LaunchAgent will also be restored: {ctx.legacy_webui_app}")
    if dry_run:
        print("Dry-run only. Nothing was changed.")
        return
    if not confirm:
        raise DeployError("A real recovery requires --confirm after reviewing rollback --dry-run.")
    stop_agent(WEBUI2_LABEL)
    stop_agent(LEGACY_WEBUI_LABEL)
    stop_agent(SERVICE_LABEL)
    for app, key, archive_name in ((ctx.service_app, "serviceAppExisted", f"{SERVICE_APP_NAME}.zip"),
                                   (ctx.webui2_app, "webUi2AppExisted", f"{WEBUI2_APP_NAME}.zip"),
                                   (ctx.legacy_webui_app, "legacyWebUiAppExisted", f"{LEGACY_WEBUI_APP_NAME}.zip")):
        if app.exists():
            shutil.rmtree(app)
        if metadata.get(key):
            shell(["/usr/bin/ditto", "-x", "-k", str(backup / archive_name), str(app.parent)])
    for home, key, archive_name in ((ctx.service_home, "serviceDirectoryExisted", "Service.zip"),
                                    (ctx.legacy_webui_home, "legacyWebUiDirectoryExisted", "WebUI.zip")):
        if metadata.get(key):
            shell(["/usr/bin/ditto", "-x", "-k", str(backup / archive_name), str(home.parent)])
    if ctx.webui2_home.exists():
        if not ctx.webui2_home.is_dir() or ctx.webui2_home.is_symlink():
            raise DeployError(f"WebUI2 working directory is not a regular directory: {ctx.webui2_home}")
        shutil.rmtree(ctx.webui2_home)
    if metadata.get("webUi2DirectoryExisted"):
        shell(["/usr/bin/ditto", "-x", "-k", str(backup / "WebUI2.zip"), str(ctx.webui2_home.parent)])
    if metadata.get("webUi2SettingsSha256") != file_hash(ctx.webui2_settings):
        raise DeployError("WebUI2 appsettings.json did not restore byte-for-byte.")
    if metadata.get("webUi2ProfilesSha256") != profile_hash(ctx.webui2_profiles):
        raise DeployError("WebUI2 browser profiles did not restore byte-for-byte.")
    for relative, _, target in runtime_helper_targets(ctx):
        restore_helper(backup / "RuntimeScripts" / relative, target, bool(metadata["runtimeScriptExisted"].get(relative)), relative)
    for relative, target in legacy_helper_targets(ctx):
        restore_helper(backup / "RuntimeScripts" / relative, target, bool(metadata["legacyRuntimeScriptExisted"].get(relative)), relative)
    saved_environment = backup / "Scripts/torrentcore.env"
    if metadata.get("environmentSha256") is not None:
        if not saved_environment.is_file():
            raise DeployError("Recovery backup lacks the prior torrentcore.env file.")
        ctx.env_file.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(saved_environment, ctx.env_file)
    else:
        ctx.env_file.unlink(missing_ok=True)
    if metadata.get("environmentSha256") != file_hash(ctx.env_file):
        raise DeployError("Scripts/torrentcore.env changed during recovery.")
    for agent, key, label in ((ctx.service_agent, "serviceLaunchAgentExisted", SERVICE_LABEL),
                              (ctx.legacy_webui_agent, "legacyWebUiLaunchAgentExisted", LEGACY_WEBUI_LABEL),
                              (ctx.webui2_agent, "webUi2LaunchAgentExisted", WEBUI2_LABEL)):
        saved = backup / "LaunchAgents" / agent.name
        if metadata.get(key):
            agent.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(saved, agent)
            shell(["launchctl", "bootstrap", launchctl_domain(), str(agent)])
            # bootstrap already starts the job; a plain kickstart starts it only if it is not running. kickstart -k
            # here would start a second copy that could leave the first running outside launchd.
            shell(["launchctl", "kickstart", f"{launchctl_domain()}/{label}"])
        elif agent.exists():
            agent.unlink()
    before = backup / ".deploy/installed.before.json"
    if before.is_file():
        shutil.copy2(before, ctx.installed_path)
    elif ctx.installed_path.exists():
        ctx.installed_path.unlink()
    rollback_id = datetime.now().strftime("%Y%m%d-%H%M%S") + f"_{history['releaseId']}_rollback"
    record_path = ctx.history_home / f"{rollback_id}.json"
    write_json_atomic(record_path, {"schemaVersion": BACKUP_SCHEMA_VERSION, "toolVersion": TOOL_VERSION, "action": "rollback", "status": "restored", "historyId": rollback_id, "applyHistory": str(history_path), "releaseId": history["releaseId"], "completedAtUtc": utc_now()})
    print(f"Manual recovery completed. History: {record_path}")


def list_history(ctx: Context) -> None:
    records = sorted(ctx.history_home.glob("*.json")) if ctx.history_home.is_dir() else []
    if not records:
        print("No TorrentCore combined deployment history exists.")
        return
    for path in records:
        try:
            value = load_json(path)
            print(f"{path.name}: {value.get('action', 'unknown')} {value.get('status', 'unknown')} {value.get('releaseId', '')}")
        except DeployError:
            print(f"{path.name}: unreadable")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="TorrentCore combined Service/WebUI2 deployment tool")
    parser.add_argument("--package-root", required=True)
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("plan")
    subparsers.add_parser("backup")
    apply_parser = subparsers.add_parser("apply")
    apply_parser.add_argument("--dry-run", action="store_true")
    apply_parser.add_argument("--confirm", action="store_true")
    subparsers.add_parser("verify")
    rollback_parser = subparsers.add_parser("rollback")
    rollback_parser.add_argument("--history", required=True)
    rollback_parser.add_argument("--dry-run", action="store_true")
    rollback_parser.add_argument("--confirm", action="store_true")
    subparsers.add_parser("history")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        ctx = Context(Path(args.package_root))
        if args.command == "plan":
            print_plan(ctx, dry_run=False)
        elif args.command == "backup":
            backup(ctx)
        elif args.command == "apply":
            apply(ctx, confirm=args.confirm, dry_run=args.dry_run)
        elif args.command == "verify":
            result = verify_installed(ctx, require_snapshot=True)
            print(f"Verify passed. Service: {result['serviceBaseUrl']}; WebUI2: {result['webUi2BaseUrl']}; "
                  f"VPN: {result['vpnConnectionPhase']}")
        elif args.command == "rollback":
            if args.confirm == args.dry_run:
                raise DeployError("Rollback requires exactly one of --dry-run or --confirm.")
            rollback(ctx, Path(args.history).expanduser().resolve(), confirm=args.confirm, dry_run=args.dry_run)
        elif args.command == "history":
            list_history(ctx)
        return 0
    except (DeployError, OSError, subprocess.SubprocessError, plistlib.InvalidFileException) as error:
        print(f"TorrentCore combined deployment failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())

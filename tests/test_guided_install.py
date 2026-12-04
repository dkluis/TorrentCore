"""Guided DMG installer and apply progress. No deployment command, launchd, or installed runtime is touched."""

import importlib.util
import io
import re
import subprocess
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
DMG = ROOT / "Scripts/ServiceAppDMG"


def load(name, relative):
    spec = importlib.util.spec_from_file_location(name, DMG / relative)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


guided = load("torrentcore_guided_install", "torrentcore_guided_install.py")
deploy = load("torrentcore_service_app_deploy_progress", "torrentcore_service_app_deploy.py")

RELEASE = {"product": "TorrentCoreManagedApps", "releaseId": "TorrentCore.2026.12.04.dick.Test",
           "installation": "Dick", "machine": "CA-Desktop"}


class MachineCheckTests(unittest.TestCase):
    def test_dick_package_runs_only_on_ca_desktop(self):
        self.assertEqual("CA-Desktop", guided.check_machine(RELEASE, {"ca-desktop"}))
        with self.assertRaisesRegex(guided.GuidedError, "is for CA-Desktop"):
            guided.check_machine(RELEASE, {"toms-mac-mini-1"})

    def test_tom_package_accepts_its_aliases(self):
        release = dict(RELEASE, installation="Tom", machine="toms-mac-mini-1")
        self.assertEqual("toms-mac-mini-1", guided.check_machine(release, {"tom-host"}))
        with self.assertRaises(guided.GuidedError):
            guided.check_machine(release, {"ca-desktop"})

    def test_shared_package_runs_anywhere(self):
        release = dict(RELEASE, installation="Shared", machine="Any compatible Arm64 Mac")
        self.assertIn("Shared", guided.check_machine(release, {"some-other-mac"}))

    def test_unknown_installation_or_mismatched_machine_is_refused(self):
        with self.assertRaisesRegex(guided.GuidedError, "Unknown package installation"):
            guided.check_machine(dict(RELEASE, installation="Test"), {"ca-server"})
        with self.assertRaisesRegex(guided.GuidedError, "names machine"):
            guided.check_machine(dict(RELEASE, machine="CA-Server"), {"ca-desktop"})


class RunStepsTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.session = Path(self.temporary.name)
        self.log = (self.session / "session.log").open("x", encoding="utf-8")
        self.addCleanup(self.log.close)
        self.commands = []

    def run_with(self, answers, codes=None, start=0):
        codes = dict(codes or {})

        def runner(args, package, log):
            self.commands.append(args)
            log.write(f"output of {' '.join(args)}\n")
            return codes.get(args[1], 0)

        output = io.StringIO()
        with patch("builtins.input", side_effect=list(answers)), redirect_stdout(output):
            code = guided.run_steps(Path("/dmg"), RELEASE, "CA-Desktop", start, self.session, self.log, runner)
        self.log.flush()
        return code, output.getvalue()

    def test_full_sequence_runs_commands_in_runbook_order(self):
        code, output = self.run_with(["y"] * len(guided.STEPS))
        self.assertEqual(0, code)
        self.assertEqual([["./install.zsh", "plan"], ["./install.zsh", "dry-run"], ["./install.zsh", "backup"],
                          ["./install.zsh", "apply", "--confirm"], ["./install.zsh", "verify"]], self.commands)
        self.assertIn("CONFIRMED BY OPERATOR - Install TorrentCore Native UI", output)
        self.assertIn("SELECTED SEQUENCE COMPLETED", output)
        saved = (self.session / "session.log").read_text()
        self.assertIn("output of ./install.zsh apply --confirm", saved)
        self.assertIn("PASSED - Verify", saved)

    def test_answering_n_stops_before_the_command(self):
        code, output = self.run_with(["y", "n"])
        self.assertEqual(0, code)
        self.assertEqual([["./install.zsh", "plan"]], self.commands)
        self.assertIn("Choose which step to run next -> Dry-run", output)
        self.assertIn("Later steps were not run.", output)

    def test_failed_apply_stops_and_warns_about_changes(self):
        code, output = self.run_with(["y"] * 4, codes={"apply": 1})
        self.assertEqual(1, code)
        self.assertEqual("apply", self.commands[-1][1])
        self.assertIn("FAILED - Apply", output)
        self.assertIn("may have made changes", output)
        self.assertNotIn("SELECTED SEQUENCE COMPLETED", output)

    def test_failed_plan_does_not_warn_about_changes(self):
        code, output = self.run_with(["y"], codes={"plan": 1})
        self.assertEqual(1, code)
        self.assertNotIn("may have made changes", output)

    def test_chosen_start_step_skips_earlier_steps(self):
        code, output = self.run_with(["y", "y", "y"], start=4)
        self.assertEqual(0, code)
        self.assertEqual([["./install.zsh", "verify"]], self.commands)
        self.assertIn("NOT RUN IN THIS SESSION - Apply", output)

    def test_interrupted_input_reports_unconfirmed_step(self):
        code, output = self.run_with([EOFError()])
        self.assertEqual(130, code)
        self.assertEqual([], self.commands)
        self.assertIn("not confirmed", output)

    def test_session_folder_is_private_under_deployment_state(self):
        session = guided.create_session(self.session)
        self.assertEqual(self.session / "TorrentCore/.deploy/guided", session.parent)
        self.assertEqual(0o700, (session.parent.stat().st_mode & 0o777))

    def test_steps_match_the_install_wrapper_commands(self):
        wrapper = (DMG / "install.zsh").read_text()
        for step in guided.STEPS:
            if step["kind"] == "command":
                self.assertIn(step["argv"][1], wrapper)


class PackagingTests(unittest.TestCase):
    def test_dmg_build_copies_the_guided_installer(self):
        text = (DMG / "build-package-dmg.zsh").read_text()
        self.assertIn('"$IMAGE_ROOT/guided-install.zsh"', text)
        self.assertIn('"$IMAGE_ROOT/Tools/torrentcore_guided_install.py"', text)

    def test_readme_shows_service_and_webui2_versions_separately(self):
        docs = load("torrentcore_package_docs", "generate-package-docs.py")
        app = lambda name, version: {"path": f"payload/osx-arm64/{name}", "bundleIdentifier": "x",
                                     "version": version, "build": "18"}
        release = {"installation": "Dick", "machine": "CA-Desktop", "runtime": "osx-arm64",
                   "releaseId": "TorrentCore.2026.12.04.dick.sample", "nativeUi": {"version": "1.1.0", "build": "18"},
                   "gitSha": "x", "builtAtUtc": "2026-12-04T18:00:00Z", "notes": "Sample", "targetHome": "~/TorrentCore",
                   "managedApps": {"service": app("TorrentCoreService.app", "1.1.0"),
                                   "webUi2": app("TorrentCoreWebUI2.app", "1.0.0")}}
        readme = docs.render_readme(release)
        self.assertIn("- Service: version `1.1.0`, build `18`", readme)
        self.assertIn("- WebUI2: version `1.0.0`, build `18`", readme)
        self.assertNotIn("Managed component version", readme)

    def test_staging_reads_each_app_version_from_its_bundle(self):
        text = (DMG / "stage-release-package.zsh").read_text()
        self.assertNotIn("COMPONENT_VERSION", text)
        self.assertNotIn('"componentVersion"', text)
        self.assertIn('SERVICE_VERSION="$(bundle_value "$SERVICE_APP_PATH" CFBundleShortVersionString)"', text)
        self.assertIn('WEBUI2_BUILD="$(bundle_value "$WEBUI2_APP_PATH" CFBundleVersion)"', text)

    def test_wrapper_refuses_package_root_argument(self):
        result = subprocess.run(["zsh", str(DMG / "guided-install.zsh"), "--package-root", "/x"],
                                capture_output=True, text=True)
        self.assertEqual(2, result.returncode)
        self.assertIn("supplied automatically", result.stderr)


class ApplyProgressTests(unittest.TestCase):
    def capture(self, action):
        errors = io.StringIO()
        with redirect_stderr(errors):
            try:
                with deploy.ApplyProgress(enabled=True) as progress:
                    action(progress)
            except deploy.DeployError:
                pass
        return errors.getvalue()

    def test_steps_are_timestamped_with_durations(self):
        def action(progress):
            progress.start("Stopping com.torrentcore.service")
            progress.finish("Stopped com.torrentcore.service")
            progress.finish("Apply completed. Next: run ./verify.zsh", total=True)
        output = self.capture(action)
        self.assertRegex(output, r"\[\d\d:\d\d:\d\d\] Stopping com\.torrentcore\.service\.\.\.")
        self.assertRegex(output, r"Stopped com\.torrentcore\.service \(\d+ seconds\)")
        self.assertRegex(output, r"Apply completed\. Next: run \./verify\.zsh \(\d+ seconds total\)")

    def test_failure_names_the_active_step(self):
        def action(progress):
            progress.start("Waiting for Service health")
            raise deploy.DeployError("no response")
        output = self.capture(action)
        self.assertIn("FAILED: Waiting for Service health; apply did not complete", output)
        self.assertNotIn("Apply completed", output)

    def test_long_step_reports_still_working(self):
        progress = deploy.ApplyProgress(enabled=True)
        errors = io.StringIO()
        with redirect_stderr(errors):
            progress.start("Backing up /Users/x/TorrentCore/Service")
            progress._last_report -= deploy.ApplyProgress.WAIT_REPORT_SECONDS
            progress._report_wait()
        self.assertIn("Still working: Backing up /Users/x/TorrentCore/Service", errors.getvalue())

    def test_disabled_progress_prints_nothing(self):
        errors = io.StringIO()
        with redirect_stderr(errors):
            progress = deploy.ApplyProgress()
            progress.start("x")
            progress.finish("y")
        self.assertEqual("", errors.getvalue())

    def test_dry_run_prints_no_progress(self):
        text = (DMG / "torrentcore_service_app_deploy.py").read_text()
        apply_function = re.search(r"(?ms)^def apply\(.*?^def _apply_confirmed", text).group(0)
        self.assertLess(apply_function.index("print_plan(ctx, dry_run=True)"),
                        apply_function.index("ApplyProgress(enabled=True)"))


if __name__ == "__main__":
    unittest.main()

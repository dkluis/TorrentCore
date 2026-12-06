"""Start-once, priority, and TCP port ownership checks for the LaunchAgent install paths.

Nothing here talks to launchd or a real port: launchctl, lsof, pgrep, and ps are replaced by stubs.
"""

import importlib.util
import plistlib
import re
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "Scripts/ServiceAppDMG/torrentcore_service_app_deploy.py"
SPEC = importlib.util.spec_from_file_location("torrentcore_service_app_deploy_ownership", SCRIPT)
assert SPEC and SPEC.loader
deploy = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(deploy)

TEMPLATES = (
    "Scripts/com.torrentcore.service.plist",
    "Scripts/com.torrentcore.webui2.plist",
    "src/TorrentCore.ServiceHost/Deployment/com.torrentcore.service.plist",
    "src/TorrentCore.WebUI2/Host/Deployment/com.torrentcore.webui2.plist",
)
INSTALL_SCRIPTS = (
    "Scripts/install-launch-agents.zsh",
    "src/TorrentCore.ServiceHost/Deployment/install.zsh",
    "src/TorrentCore.WebUI2/Host/Deployment/install.zsh",
)


class LaunchAgentDefinitionTests(unittest.TestCase):
    def test_templates_run_at_standard_priority_without_low_priority_io(self):
        for relative in TEMPLATES:
            text = (ROOT / relative).read_text()
            # The Scripts templates hold an environment placeholder, so read the keys from the text.
            match = re.search(r"<key>ProcessType</key>\s*<string>([^<]*)</string>", text)
            self.assertIsNotNone(match, relative)
            self.assertEqual("Standard", match.group(1), relative)
            self.assertNotIn("LowPriorityIO", text, relative)

    def test_install_paths_do_not_force_a_second_start_after_bootstrap(self):
        for relative in INSTALL_SCRIPTS:
            text = (ROOT / relative).read_text()
            self.assertIn("bootstrap", text, relative)
            self.assertIsNone(re.search(r"^\s*launchctl kickstart -k", text, re.M), relative)

    def test_manage_script_restarts_with_kill_only_for_a_loaded_job(self):
        text = (ROOT / "Scripts/ManageTorrentCoreLaunchAgents.zsh").read_text()
        start = re.search(r"(?ms)^start_service\(\) \{\n.*?^\}$", text)
        restart = re.search(r"(?ms)^restart_service\(\) \{\n.*?^\}$", text)
        self.assertIsNotNone(start)
        self.assertIsNotNone(restart)
        command = "launchctl kickstart -k"
        self.assertNotIn(command, start.group(0))
        loaded, _, not_loaded = restart.group(0).partition("else")
        self.assertIn(command, loaded)
        self.assertNotIn(command, not_loaded)

    def test_launchers_hold_stop_signals_across_fork(self):
        for relative in ("Scripts/ServiceApp/torrentcore-service-launcher.c",
                         "Scripts/WebUI2App/torrentcore-webui2-launcher.c"):
            text = (ROOT / relative).read_text()
            block = text.index("sigprocmask(SIG_BLOCK")
            fork = text.index("fork()")
            recorded = text.index("child_pid = pid;")
            restored = text.index("sigprocmask(SIG_SETMASK, &previous_mask, NULL);", recorded)
            self.assertLess(block, fork, relative)
            self.assertLess(recorded, restored, relative)


class DeployerPortOwnerTests(unittest.TestCase):
    def test_listener_inside_launchd_tree_passes(self):
        status, message = deploy.evaluate_port_owner("Service", 7033, 100, {101}, {100, 101}, lambda pid: "x")
        self.assertEqual("passed", status)
        self.assertIn("100", message)

    def test_listener_outside_launchd_tree_fails_naming_the_process(self):
        status, message = deploy.evaluate_port_owner(
            "WebUI2", 7510, 100, {101, 555}, {100, 101}, lambda pid: f"/old/TorrentCore.WebUI2 {pid}")
        self.assertEqual("failed", status)
        self.assertIn("PID 555 (/old/TorrentCore.WebUI2 555)", message)
        self.assertIn("TCP port 7510", message)
        self.assertNotIn("PID 101", message)

    def test_no_visible_listener_is_reported(self):
        status, _ = deploy.evaluate_port_owner("Service", 7033, 100, set(), {100}, lambda pid: "x")
        self.assertEqual("not-listening", status)

    def test_agent_pid_reads_launchctl_print(self):
        output = "gui/501/com.torrentcore.service = {\n\tstate = running\n\tpid = 4242\n\tprogram = /x\n}\n"
        result = subprocess.CompletedProcess([], 0, stdout=output, stderr="")
        with patch.object(deploy, "shell", return_value=result):
            self.assertEqual(4242, deploy.agent_pid("com.torrentcore.service"))
        idle = subprocess.CompletedProcess([], 0, stdout="\tstate = not running\n", stderr="")
        with patch.object(deploy, "shell", return_value=idle):
            self.assertIsNone(deploy.agent_pid("com.torrentcore.service"))

    def test_verify_port_owner_raises_for_foreign_listener(self):
        with patch.object(deploy, "agent_pid", return_value=100), \
                patch.object(deploy, "tcp_listener_pids", return_value={555}), \
                patch.object(deploy, "process_tree_pids", return_value={100, 101}), \
                patch.object(deploy, "process_command", return_value="/stale/TorrentCoreService"):
            with self.assertRaisesRegex(deploy.DeployError, r"PID 555 \(/stale/TorrentCoreService\)"):
                deploy.verify_port_owner("Service", deploy.SERVICE_LABEL, "http://127.0.0.1:7033")

    def test_verify_port_owner_raises_when_agent_is_not_running(self):
        with patch.object(deploy, "agent_pid", return_value=None):
            with self.assertRaisesRegex(deploy.DeployError, "no running process"):
                deploy.verify_port_owner("WebUI2", deploy.WEBUI2_LABEL, "http://127.0.0.1:7510")

    def test_verify_port_owner_accepts_launcher_child(self):
        with patch.object(deploy, "agent_pid", return_value=100), \
                patch.object(deploy, "tcp_listener_pids", return_value={101}), \
                patch.object(deploy, "process_tree_pids", return_value={100, 101}):
            deploy.verify_port_owner("Service", deploy.SERVICE_LABEL, "http://127.0.0.1:7033")

    def test_process_query_treats_exit_one_as_no_match_and_higher_as_error(self):
        empty = subprocess.CompletedProcess([], 1, stdout="", stderr="")
        with patch.object(deploy, "shell", return_value=empty):
            self.assertEqual([], deploy.run_process_query(["lsof"], "lsof"))
        broken = subprocess.CompletedProcess([], 2, stdout="", stderr="bad option")
        with patch.object(deploy, "shell", return_value=broken):
            with self.assertRaisesRegex(deploy.DeployError, "bad option"):
                deploy.run_process_query(["lsof"], "lsof")


ZSH_FUNCTIONS = ("url_port", "agent_pid", "process_query", "process_tree_pids", "verify_port_owner")

# Stubs: launchd PID 100 has launcher child 101; the listener PIDs come from $LISTENERS.
ZSH_STUBS = r'''
LAUNCHD_DOMAIN=gui/501
tc_log_error() { print -r -- "ERROR $*" >&2 }
sleep() { : }
launchctl() { [[ -n "${TRACKED_PID}" ]] && print -- "	pid = ${TRACKED_PID}"; return 0 }
lsof() { [[ -z "${LISTENERS}" ]] && return 1; print -l -- ${=LISTENERS} }
pgrep() { [[ "$2" == 100 ]] && { print -- 101; return 0 }; return 1 }
ps() { print -- "/stale/copy/TorrentCoreService" }
'''


class DeployerVpnStateTests(unittest.TestCase):
    URL = "http://127.0.0.1:7033/api/host/status"

    def test_a_settled_state_passes_without_reading_again(self):
        with patch.object(deploy, "wait_for_json") as read:
            host = deploy.wait_for_settled_vpn_phase(self.URL, {"vpnConnectionPhase": "Ready"})
        self.assertEqual("Ready", host["vpnConnectionPhase"])
        read.assert_not_called()

    def test_a_starting_service_is_read_again_until_it_settles(self):
        replies = [{"vpnConnectionPhase": "Activating"}, {"vpnConnectionPhase": "Ready"}]
        with patch.object(deploy, "wait_for_json", side_effect=replies) as read, \
                patch.object(deploy.time, "sleep"):
            host = deploy.wait_for_settled_vpn_phase(self.URL, {"vpnConnectionPhase": "Checking"})
        self.assertEqual("Ready", host["vpnConnectionPhase"])
        self.assertEqual(2, read.call_count)

    def test_a_service_still_starting_at_the_timeout_fails_naming_the_state(self):
        clock = iter([0.0, 1.0, 200.0])
        with patch.object(deploy, "wait_for_json", return_value={"vpnConnectionPhase": "Activating"}), \
                patch.object(deploy.time, "sleep"), \
                patch.object(deploy.time, "monotonic", side_effect=lambda: next(clock)):
            with self.assertRaisesRegex(deploy.DeployError, "still starting after 120 seconds: VPN state Activating"):
                deploy.wait_for_settled_vpn_phase(self.URL, {"vpnConnectionPhase": "Activating"})

    def test_an_unknown_state_fails_at_once(self):
        with patch.object(deploy, "wait_for_json") as read:
            with self.assertRaisesRegex(deploy.DeployError, "unexpected VPN state: Suspending"):
                deploy.wait_for_settled_vpn_phase(self.URL, {"vpnConnectionPhase": "Suspending"})
            with self.assertRaisesRegex(deploy.DeployError, "unexpected VPN state: <missing>"):
                deploy.wait_for_settled_vpn_phase(self.URL, {})
        read.assert_not_called()


class InstallScriptPortOwnerTests(unittest.TestCase):
    def run_check(self, urls, tracked_pid, listeners):
        script = (ROOT / "Scripts/install-launch-agents.zsh").read_text()
        functions = []
        for name in ZSH_FUNCTIONS:
            match = re.search(r"(?ms)^" + name + r"\(\) \{\n.*?^\}$", script)
            self.assertIsNotNone(match, name)
            functions.append(match.group(0))
        command = "set -euo pipefail\n" + ZSH_STUBS + "\n".join(functions)
        command += '\nverify_port_owner Service com.torrentcore.service "$1"\n'
        env = {"PATH": "/usr/bin:/bin", "TRACKED_PID": tracked_pid, "LISTENERS": listeners}
        return subprocess.run(["zsh", "-c", command, "test", urls], env=env, capture_output=True, text=True)

    def test_url_port_reads_first_url(self):
        script = (ROOT / "Scripts/install-launch-agents.zsh").read_text()
        function = re.search(r"(?ms)^url_port\(\) \{\n.*?^\}$", script).group(0)
        for urls, port in (("http://127.0.0.1:7033", "7033"), ("http://0.0.0.0:7510/;http://[::1]:7511", "7510")):
            result = subprocess.run(["zsh", "-c", function + '\nurl_port "$1"', "test", urls],
                                    capture_output=True, text=True, check=True)
            self.assertEqual(port, result.stdout.strip())
        result = subprocess.run(["zsh", "-c", function + '\nurl_port "$1"', "test", "http://localhost"],
                                capture_output=True, text=True)
        self.assertNotEqual(0, result.returncode)

    def test_listener_in_launchd_tree_passes(self):
        result = self.run_check("http://127.0.0.1:7033", "100", "101")
        self.assertEqual(0, result.returncode, result.stderr)
        self.assertIn("belongs to the launchd-tracked process 100", result.stdout)

    def test_foreign_listener_fails_naming_the_process(self):
        result = self.run_check("http://127.0.0.1:7033", "100", "101 555")
        self.assertNotEqual(0, result.returncode)
        self.assertIn("held by PID 555 (/stale/copy/TorrentCoreService)", result.stderr)
        self.assertNotIn("PID 101", result.stderr)

    def test_no_listener_fails_after_waiting(self):
        result = self.run_check("http://127.0.0.1:7033", "100", "")
        self.assertNotEqual(0, result.returncode)
        self.assertIn("nothing is listening on TCP port 7033", result.stderr)

    def test_not_running_agent_fails(self):
        result = self.run_check("http://127.0.0.1:7033", "", "555")
        self.assertNotEqual(0, result.returncode)
        self.assertIn("has no running process", result.stderr)


if __name__ == "__main__":
    unittest.main()

"""Focused, disposable tests for the Service/WebUI2 managed deploy tool and legacy WebUI retirement."""

import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "Scripts/ServiceAppDMG/torrentcore_service_app_deploy.py"
SPEC = importlib.util.spec_from_file_location("torrentcore_service_app_deploy", SCRIPT)
assert SPEC and SPEC.loader
deploy = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(deploy)


class WebUI2DeploymentTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.package = self.root / "package"
        self.package.mkdir()
        self.home = self.root / "home"
        self.home.mkdir()
        self.arch = patch.object(deploy, "current_runtime", return_value="osx-arm64")
        self.arch.start()
        self.addCleanup(self.arch.stop)
        self.user_home = patch.object(deploy.Path, "home", return_value=self.home)
        self.user_home.start()
        self.addCleanup(self.user_home.stop)

    def context(self, include_legacy_webui=False):
        apps = {
            "service": {"path": "payload/osx-arm64/TorrentCoreService.app", "runtime": "osx-arm64", "sha256": "x",
                        "version": "1.1.0", "build": "18"},
            "webUi2": {"path": "payload/osx-arm64/TorrentCoreWebUI2.app", "runtime": "osx-arm64", "sha256": "z",
                       "version": "1.0.0", "build": "18"},
        }
        if include_legacy_webui:
            apps["webUi"] = {"path": "payload/osx-arm64/TorrentCoreWebUI.app", "runtime": "osx-arm64", "sha256": "y"}
        (self.package / "release.json").write_text(json.dumps({"product": deploy.PRODUCT, "releaseId": "test", "managedApps": apps}))
        return deploy.Context(self.package)

    def stage_helpers(self, ctx):
        for relative in deploy.RUNTIME_SCRIPT_FILES:
            path = ctx.runtime_scripts / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(f"content for {relative}")
            path.chmod(0o755 if path.suffix == ".zsh" else 0o644)

    def test_package_with_legacy_webui_is_rejected(self):
        with self.assertRaisesRegex(deploy.DeployError, "retired legacy WebUI"):
            self.context(include_legacy_webui=True)

    def test_package_without_webui2_is_rejected(self):
        apps = {"service": {"path": "payload/osx-arm64/TorrentCoreService.app", "runtime": "osx-arm64", "sha256": "x",
                            "version": "1.1.0", "build": "18"}}
        (self.package / "release.json").write_text(json.dumps({"product": deploy.PRODUCT, "releaseId": "test", "managedApps": apps}))
        with self.assertRaisesRegex(deploy.DeployError, "no webUi2 managed app"):
            deploy.Context(self.package)

    def test_service_and_webui2_keep_their_own_versions(self):
        ctx = self.context()
        self.assertEqual(("1.1.0", "18"), (ctx.service_metadata["version"], ctx.service_metadata["build"]))
        self.assertEqual(("1.0.0", "18"), (ctx.webui2_metadata["version"], ctx.webui2_metadata["build"]))

    def test_app_without_version_or_build_is_rejected(self):
        apps = {
            "service": {"path": "payload/osx-arm64/TorrentCoreService.app", "runtime": "osx-arm64", "sha256": "x",
                        "version": "1.1.0", "build": "18"},
            "webUi2": {"path": "payload/osx-arm64/TorrentCoreWebUI2.app", "runtime": "osx-arm64", "sha256": "z",
                       "version": "1.0.0"},
        }
        (self.package / "release.json").write_text(json.dumps({"product": deploy.PRODUCT, "releaseId": "test", "managedApps": apps}))
        with self.assertRaisesRegex(deploy.DeployError, "no version and build for the webUi2"):
            deploy.Context(self.package)

    def test_runtime_helpers_use_webui2_template_not_legacy(self):
        self.assertIn("com.torrentcore.webui2.plist", deploy.RUNTIME_SCRIPT_FILES)
        self.assertNotIn("com.torrentcore.webui.plist", deploy.RUNTIME_SCRIPT_FILES)
        self.assertEqual(deploy.LEGACY_RUNTIME_SCRIPT_FILES, ("com.torrentcore.webui.plist",))

    def test_runtime_scripts_are_allowlisted_and_exclude_environment(self):
        ctx = self.context()
        self.stage_helpers(ctx)
        deploy.verify_runtime_scripts(ctx)
        (ctx.runtime_scripts / "torrentcore.env").write_text("SECRET=machine-local")
        with self.assertRaisesRegex(deploy.DeployError, "supported helper set"):
            deploy.verify_runtime_scripts(ctx)

    def test_install_helpers_preserves_machine_environment_and_nested_paths(self):
        ctx = self.context()
        self.stage_helpers(ctx)
        ctx.env_file.parent.mkdir(parents=True)
        ctx.env_file.write_bytes(b"custom environment\n")
        deploy.install_runtime_helpers(ctx, "test")
        deploy.verify_runtime_helpers_installed(ctx)
        self.assertEqual(ctx.env_file.read_bytes(), b"custom environment\n")
        self.assertEqual((ctx.torrentcore_home / "Scripts/lib/torrentcore-common.zsh").read_text(),
                         "content for lib/torrentcore-common.zsh")

    def test_empty_new_profile_directory_has_no_profile_content_hash(self):
        ctx = self.context()
        self.assertIsNone(deploy.profile_hash(ctx.webui2_profiles))
        ctx.webui2_profiles.mkdir(parents=True)
        self.assertIsNone(deploy.profile_hash(ctx.webui2_profiles))
        (ctx.webui2_profiles / "browser.json").write_text('{"profiles":[]}')
        self.assertIsNotNone(deploy.profile_hash(ctx.webui2_profiles))

    def test_backup_records_relative_helper_names_and_saves_prior_files(self):
        ctx = self.context()
        prior = ctx.torrentcore_home / "Scripts/lib/torrentcore-common.zsh"
        prior.parent.mkdir(parents=True)
        prior.write_text("prior helper")
        ctx.env_file.write_text("HOST_SETTING=custom\n")
        with patch.object(deploy, "archive_directory", side_effect=lambda source, archive: archive.touch() or True):
            backup, metadata = deploy.create_backup(ctx)
        self.assertEqual(set(metadata["runtimeScriptExisted"]), set(deploy.RUNTIME_SCRIPT_FILES))
        self.assertTrue(metadata["runtimeScriptExisted"]["lib/torrentcore-common.zsh"])
        self.assertFalse(metadata["runtimeScriptExisted"]["agentstatus.zsh"])
        self.assertEqual((backup / "RuntimeScripts/lib/torrentcore-common.zsh").read_text(), "prior helper")
        self.assertEqual((backup / "Scripts/torrentcore.env").read_text(), "HOST_SETTING=custom\n")

    def test_rollback_rejects_other_release_before_mutation(self):
        ctx = self.context()
        history = self.root / "old-history.json"
        history.write_text(json.dumps({"action": "apply", "status": "applied", "releaseId": "old"}))
        with self.assertRaisesRegex(deploy.DeployError, "same mounted release"):
            deploy.rollback_plan(ctx, history)

    def rollback_metadata(self, **overrides):
        metadata = {
            "product": deploy.PRODUCT, "releaseId": "test",
            "serviceAppExisted": False, "webUi2AppExisted": False, "legacyWebUiAppExisted": False,
            "serviceDirectoryExisted": False, "webUi2DirectoryExisted": False, "legacyWebUiDirectoryExisted": False,
            "serviceLaunchAgentExisted": False, "webUi2LaunchAgentExisted": False,
            "legacyWebUiLaunchAgentExisted": False,
            "webUi2SettingsSha256": None, "webUi2ProfilesSha256": None, "environmentSha256": None,
            "runtimeScriptExisted": {name: False for name in deploy.RUNTIME_SCRIPT_FILES},
            "legacyRuntimeScriptExisted": {name: False for name in deploy.LEGACY_RUNTIME_SCRIPT_FILES},
        }
        metadata.update(overrides)
        return metadata

    def write_rollback_history(self, ctx, metadata):
        backup = self.root / "backup"
        backup.mkdir(exist_ok=True)
        (backup / "backup.json").write_text(json.dumps(metadata))
        history = self.root / "history.json"
        history.write_text(json.dumps({"action": "apply", "status": "applied", "releaseId": "test",
                                       "home": str(ctx.user_home), "backupRoot": str(backup)}))
        return backup, history

    def test_rollback_preflight_rejects_missing_legacy_webui_agent(self):
        ctx = self.context()
        _, history = self.write_rollback_history(ctx, self.rollback_metadata(legacyWebUiLaunchAgentExisted=True))
        with self.assertRaisesRegex(deploy.DeployError, "com.torrentcore.webui.plist LaunchAgent"):
            deploy.rollback_plan(ctx, history)

    def test_rollback_preflight_accepts_complete_legacy_backup(self):
        ctx = self.context()
        backup, history = self.write_rollback_history(ctx, self.rollback_metadata(
            legacyWebUiAppExisted=True, legacyWebUiLaunchAgentExisted=True,
            legacyRuntimeScriptExisted={"com.torrentcore.webui.plist": True}))
        (backup / "TorrentCoreWebUI.app.zip").write_text("zip")
        (backup / "LaunchAgents").mkdir()
        (backup / "LaunchAgents/com.torrentcore.webui.plist").write_text("plist")
        (backup / "RuntimeScripts").mkdir()
        (backup / "RuntimeScripts/com.torrentcore.webui.plist").write_text("template")
        _, _, metadata = deploy.rollback_plan(ctx, history)
        self.assertTrue(metadata["legacyWebUiAppExisted"])

    def test_rollback_preflight_rejects_missing_prior_helper(self):
        ctx = self.context()
        backup = self.root / "backup"
        backup.mkdir()
        metadata = self.rollback_metadata(
            runtimeScriptExisted={name: name == "agentstatus.zsh" for name in deploy.RUNTIME_SCRIPT_FILES})
        (backup / "backup.json").write_text(json.dumps(metadata))
        history = self.root / "history.json"
        history.write_text(json.dumps({"action": "apply", "status": "applied", "releaseId": "test",
                                       "home": str(ctx.user_home), "backupRoot": str(backup)}))
        with self.assertRaisesRegex(deploy.DeployError, "lacks runtime helper"):
            deploy.rollback_plan(ctx, history)

    def test_backup_records_legacy_webui_install(self):
        ctx = self.context()
        ctx.legacy_webui_app.mkdir(parents=True)
        ctx.legacy_webui_agent.parent.mkdir(parents=True)
        ctx.legacy_webui_agent.write_text("legacy agent")
        legacy_template = ctx.torrentcore_home / "Scripts/com.torrentcore.webui.plist"
        legacy_template.parent.mkdir(parents=True)
        legacy_template.write_text("legacy template")
        with patch.object(deploy, "archive_directory", side_effect=lambda source, archive: archive.touch() or True):
            backup, metadata = deploy.create_backup(ctx)
        self.assertTrue(metadata["legacyWebUiAppExisted"])
        self.assertTrue(metadata["legacyWebUiLaunchAgentExisted"])
        self.assertEqual(metadata["legacyRuntimeScriptExisted"], {"com.torrentcore.webui.plist": True})
        self.assertTrue((backup / "TorrentCoreWebUI.app.zip").is_file())
        self.assertEqual((backup / "LaunchAgents/com.torrentcore.webui.plist").read_text(), "legacy agent")
        self.assertEqual((backup / "RuntimeScripts/com.torrentcore.webui.plist").read_text(), "legacy template")

    def test_retire_legacy_webui_removes_agent_app_and_template_but_keeps_working_directory(self):
        ctx = self.context()
        ctx.legacy_webui_app.mkdir(parents=True)
        (ctx.legacy_webui_app / "old").write_text("old")
        ctx.legacy_webui_agent.parent.mkdir(parents=True)
        ctx.legacy_webui_agent.write_text("legacy agent")
        legacy_template = ctx.torrentcore_home / "Scripts/com.torrentcore.webui.plist"
        legacy_template.parent.mkdir(parents=True)
        legacy_template.write_text("legacy template")
        ctx.legacy_webui_home.mkdir(parents=True)
        (ctx.legacy_webui_home / "appsettings.json").write_text("{}")
        retired = deploy.retire_legacy_webui(ctx, "test")
        self.assertFalse(ctx.legacy_webui_agent.exists())
        self.assertFalse(ctx.legacy_webui_app.exists())
        self.assertFalse(legacy_template.exists())
        self.assertEqual(retired, [ctx.apps_home / ".TorrentCoreWebUI.app.test.previous"])
        self.assertTrue((retired[0] / "old").is_file())
        self.assertTrue((ctx.legacy_webui_home / "appsettings.json").is_file())

    def test_retire_legacy_webui_is_noop_when_not_installed(self):
        ctx = self.context()
        self.assertEqual(deploy.retire_legacy_webui(ctx, "test"), [])

    def test_verify_legacy_webui_retired_rejects_remaining_agent(self):
        ctx = self.context()
        ctx.legacy_webui_agent.parent.mkdir(parents=True)
        ctx.legacy_webui_agent.write_text("legacy agent")
        with patch.object(deploy, "agent_loaded", return_value=False):
            with self.assertRaisesRegex(deploy.DeployError, "LaunchAgent is still installed"):
                deploy.verify_legacy_webui_retired(ctx)

    def test_verify_legacy_webui_retired_rejects_loaded_label(self):
        ctx = self.context()
        with patch.object(deploy, "agent_loaded", return_value=True):
            with self.assertRaisesRegex(deploy.DeployError, "still loaded"):
                deploy.verify_legacy_webui_retired(ctx)

    def test_replace_staged_apps_replaces_both_targets_and_retains_previous(self):
        ctx = self.context()
        ctx.apps_home.mkdir(parents=True)
        staged = []
        for app in (ctx.service_app, ctx.webui2_app):
            app.mkdir()
            (app / "old").write_text("old")
            new = ctx.apps_home / f".{app.name}.staging"
            new.mkdir()
            (new / "new").write_text("new")
            staged.append(new)
        retired = deploy.replace_staged_apps(ctx, staged[0], staged[1], "test")
        self.assertEqual(len(retired), 2)
        for app, old in zip((ctx.service_app, ctx.webui2_app), retired):
            self.assertTrue((app / "new").is_file())
            self.assertTrue((old / "old").is_file())

    def test_second_app_replace_failure_restores_all_previous_apps(self):
        ctx = self.context()
        ctx.apps_home.mkdir(parents=True)
        staged = []
        for app in (ctx.service_app, ctx.webui2_app):
            app.mkdir()
            (app / "old").write_text("old")
            staging = ctx.apps_home / f".{app.name}.staging"
            staging.mkdir()
            (staging / "new").write_text("new")
            staged.append(staging)

        actual_replace = os.replace

        def fail_second_stage(source, target):
            if source == staged[1] and target == ctx.webui2_app:
                raise OSError("injected second-app replacement failure")
            return actual_replace(source, target)

        with patch.object(deploy.os, "replace", side_effect=fail_second_stage):
            with self.assertRaisesRegex(OSError, "injected second-app replacement failure"):
                deploy.replace_staged_apps(ctx, staged[0], staged[1], "test")

        for app in (ctx.service_app, ctx.webui2_app):
            self.assertTrue((app / "old").is_file())
            self.assertFalse((app / "new").exists())
            self.assertFalse((app.parent / f".{app.name}.test.previous").exists())


if __name__ == "__main__":
    unittest.main()

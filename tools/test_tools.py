"""Testy narzędzi wydania: python3 -m unittest discover -s tools -p "test_*.py"."""
from __future__ import annotations

import io
import json
import os
import sys
import tempfile
import threading
import unittest
from contextlib import redirect_stderr, redirect_stdout
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import changelog  # noqa: E402
import drive_upload  # noqa: E402
import play_upload  # noqa: E402
import version  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent

LOG = """# Changelog

## [Nieopublikowane]

### Naprawione

- Ręczny wpis

## [0.1.0] - 2026-12-01

### Dodane

- Coś (#1)
"""


class VersionTest(unittest.TestCase):
    def test_version_code(self) -> None:
        self.assertEqual(version.version_code("0.0.1"), 1)
        self.assertEqual(version.version_code("1.2.3"), 10203)

    def test_minor_over_99_rejected(self) -> None:
        with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            version.parse("0.100.0")

    def test_next_version(self) -> None:
        self.assertEqual(version.next_version("0.1.9", "patch"), "0.1.10")
        self.assertEqual(version.next_version("0.1.9", "minor"), "0.2.0")
        self.assertEqual(version.next_version("0.1.9", "major"), "1.0.0")
        self.assertEqual(version.next_version("0.1.9", "0.5.0"), "0.5.0")

    def test_check_ok(self) -> None:
        self.assertEqual(version.check_errors("version: 0.1.0+100\n", LOG, "v0.1.0"), [])

    def test_check_catches_code_tag_and_changelog(self) -> None:
        errors = version.check_errors("version: 0.2.0+7\n", LOG, "v0.3.0")
        joined = "\n".join(errors)
        self.assertIn("versionCode powinien być 200", joined)
        self.assertIn("najnowsza wydana sekcja to 0.1.0", joined)
        self.assertIn("tag v0.3.0", joined)

    def test_tag_needs_released_section(self) -> None:
        log = "# Changelog\n\n## [Nieopublikowane]\n"
        self.assertTrue(version.check_errors("version: 0.0.1+1\n", log, "v0.0.1"))
        self.assertEqual(version.check_errors("version: 0.0.1+1\n", log, None), [])

    def test_release_changelog_merges_manual_and_generated(self) -> None:
        out = version.release_changelog(LOG, "0.2.0", {"Dodane": ["Nowy tryb (#5)"]}, "2026-12-21")
        self.assertIn("## [Nieopublikowane]\n\n## [0.2.0] - 2026-12-21", out)
        new = version.section_body(out, "0.2.0") or ""
        self.assertIn("- Nowy tryb (#5)", new)
        self.assertIn("- Ręczny wpis", new)
        self.assertEqual(version.section_body(out, version.UNRELEASED), "")

    def test_repo_is_consistent(self) -> None:
        pubspec = (ROOT / "client" / "pubspec.yaml").read_text(encoding="utf-8")
        log = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
        self.assertEqual(version.check_errors(pubspec, log, None), [])


class ChangelogTest(unittest.TestCase):
    def test_category_by_branch_and_label(self) -> None:
        self.assertEqual(changelog.category({"head": {"ref": "feat/x"}}), "Dodane")
        self.assertEqual(changelog.category({"head": {"ref": "fix/x"}}), "Naprawione")
        self.assertEqual(changelog.category({"head": {"ref": "ci/x"}}), "Zmienione")
        self.assertIsNone(changelog.category({"head": {"ref": "chore/wydanie-0.1.0"}}))
        self.assertIsNone(changelog.category({"head": {"ref": "feat/x"}, "labels": [{"name": "bez-changelogu"}]}))


class PlayUploadTest(unittest.TestCase):
    def test_release_body_languages(self) -> None:
        body = play_upload.release_body("internal", 100, {"pl": "Nowość", "en": "New"}, "completed", "0.1.0")
        release = body["releases"][0]
        self.assertEqual(release["versionCodes"], ["100"])
        self.assertEqual(release["name"], "0.1.0")
        langs = {n["language"]: n["text"] for n in release["releaseNotes"]}
        self.assertEqual(langs, {"pl-PL": "Nowość", "en-US": "New", "en-GB": "New"})

    def test_play_notes_strip_links_refs_and_headings(self) -> None:
        text = play_upload.play_notes("### Dodane\n\n- Tryb [Szał](https://x.y) (#12)\n- https://a.b")
        self.assertEqual(text, "Dodane\n\n- Tryb Szał")

    def test_play_notes_truncated(self) -> None:
        self.assertLessEqual(len(play_upload.play_notes("a" * 900)), play_upload.NOTES_LIMIT)

    def test_player_notes_need_both_sections(self) -> None:
        self.assertEqual(play_upload.parse_player_notes("## pl\nA\n## en\nB\n"), {"pl": "A", "en": "B"})
        with self.assertRaises(ValueError):
            play_upload.parse_player_notes("## pl\nA\n")

    def test_no_production_track(self) -> None:
        self.assertNotIn("production", play_upload.TRACKS)
        with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            play_upload.main(["--aab", __file__, "--track", "production"])

    def test_missing_key_is_warning(self) -> None:
        with mock.patch.dict("os.environ", {"PLAY_SERVICE_ACCOUNT_JSON": ""}), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(play_upload.main(["--aab", __file__]), 0)
        self.assertIn("pomijam", out.getvalue())

    def test_dry_run_prints_body(self) -> None:
        with redirect_stdout(io.StringIO()) as out:
            self.assertEqual(play_upload.main(["--aab", __file__, "--dry-run", "--name", "0.1.0"]), 0)
        self.assertEqual(json.loads(out.getvalue())["track"], "internal")

    def test_failed_upload_deletes_edit(self) -> None:
        service = mock.MagicMock()
        edits = service.edits.return_value
        edits.insert.return_value.execute.return_value = {"id": "e1"}
        edits.bundles.return_value.upload.return_value.execute.side_effect = RuntimeError("boom")
        sys.modules.setdefault("googleapiclient", mock.MagicMock())
        sys.modules.setdefault("googleapiclient.http", mock.MagicMock())
        with self.assertRaises(RuntimeError):
            play_upload.upload(service, "p", __file__, "internal", {}, "completed", None)
        edits.delete.assert_called_once_with(packageName="p", editId="e1")
        edits.commit.assert_not_called()

    def test_player_notes_files(self) -> None:
        """Każdy docs/opisy-play/X.Y.Z.md ma sekcje pl i en, każda do 500 znaków."""
        for path in sorted((ROOT / "docs" / "opisy-play").glob("*.*.*.md")):
            with self.subTest(path.name):
                notes = play_upload.parse_player_notes(path.read_text(encoding="utf-8-sig"))
                for text in notes.values():
                    self.assertLessEqual(len(play_upload.clean_notes(text)), play_upload.NOTES_LIMIT)


class FakeDrive(BaseHTTPRequestHandler):
    """Dysk w pamięci: jeden plik z trzema wersjami; `fail` to ścieżka zwracająca 403."""
    calls: list[tuple[str, str]] = []
    content = b""
    fail = ""

    def reply(self) -> None:
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        FakeDrive.calls.append((self.command, self.path.split("?")[0]))
        allowed = self.headers["Authorization"] == "Bearer tok" and not (self.fail and self.fail in self.path)
        self.send_response(200 if allowed else 403)
        out: dict = {"headRevisionId": "r3"}
        if self.command == "PATCH":
            self.send_header("Location", f"http://127.0.0.1:{self.server.server_port}/session")
        elif self.command == "PUT":
            FakeDrive.content = body
            out = {"size": str(len(body))}
        elif self.path.split("?")[0].endswith("/revisions"):
            out = {"revisions": [{"id": "r1"}, {"id": "r2"}, {"id": "r3"}]}
        self.end_headers()
        self.wfile.write(json.dumps(out).encode())

    do_GET = do_PATCH = do_PUT = do_DELETE = reply

    def log_message(self, *args: object) -> None:
        pass


class DriveUploadTest(unittest.TestCase):
    def setUp(self) -> None:
        FakeDrive.calls, FakeDrive.content, FakeDrive.fail = [], b"", ""
        server = HTTPServer(("127.0.0.1", 0), FakeDrive)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.api = f"http://127.0.0.1:{server.server_port}"
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.apk = Path(folder.name) / "psf.apk"
        self.apk.write_bytes(b"apk" * 50_000)

    def run_main(self, token: str = "tok") -> tuple[int, str]:
        out = io.StringIO()
        upload, clean = drive_upload.upload, drive_upload.delete_old_revisions
        with mock.patch.dict(os.environ, {"DRIVE_ACCESS_TOKEN": token}), redirect_stdout(out), \
                mock.patch.object(drive_upload, "upload", lambda *a: upload(*a, api=self.api)), \
                mock.patch.object(drive_upload, "delete_old_revisions", lambda *a: clean(*a, api=self.api)):
            code = drive_upload.main(["--file-id", "plik", "--apk", str(self.apk), "--description", "0.1.0"])
        return code, out.getvalue()

    def test_replaces_content_and_keeps_only_current_revision(self) -> None:
        code, _ = self.run_main()
        self.assertEqual(code, 0)
        self.assertEqual(FakeDrive.content, self.apk.read_bytes())
        deleted = [path.rsplit("/", 1)[1] for method, path in FakeDrive.calls if method == "DELETE"]
        self.assertEqual(deleted, ["r1", "r2"])

    def test_failed_upload_fails_job_and_deletes_nothing(self) -> None:
        for token, fail in (("zly", ""), ("tok", "/session"), ("", "")):
            with self.subTest(token=token, fail=fail):
                FakeDrive.calls, FakeDrive.fail = [], fail
                code, out = self.run_main(token)
                self.assertEqual(code, 1)
                self.assertIn("::error::", out)
                self.assertNotIn("DELETE", [method for method, _ in FakeDrive.calls])

    def test_failed_cleanup_is_only_a_warning(self) -> None:
        FakeDrive.fail = "/revisions"
        code, out = self.run_main()
        self.assertEqual(code, 0)
        self.assertIn("::warning::", out)


if __name__ == "__main__":
    unittest.main()

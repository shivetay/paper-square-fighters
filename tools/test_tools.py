"""Testy narzędzi wydania: python3 -m unittest discover -s tools -p "test_*.py"."""
from __future__ import annotations

import io
import json
import sys
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import changelog  # noqa: E402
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


if __name__ == "__main__":
    unittest.main()

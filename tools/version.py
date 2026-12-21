#!/usr/bin/env python3
"""Wersja aplikacji i changelog w jednym miejscu.

Wersja (SemVer, MAJOR.MINOR.PATCH) żyje w dwóch miejscach, które ten skrypt trzyma w zgodzie:
  client/pubspec.yaml  version: X.Y.Z+N (N = versionCode w Google Play = MAJOR*10000 + MINOR*100 + PATCH)
  CHANGELOG.md         sekcja "## [X.Y.Z] - RRRR-MM-DD"

Użycie:
  python3 tools/version.py current               wypisuje bieżącą wersję
  python3 tools/version.py code                  wypisuje versionCode
  python3 tools/version.py check [--tag vX.Y.Z]  sprawdza zgodność (CI); z --tag także tag gita
  python3 tools/version.py bump patch|minor|major|X.Y.Z [--repo owner/name] [--bez-pr]
                                                 tworzy sekcję wydania ze scalonych PR-ów (tools/changelog.py)
                                                 i ręcznych wpisów z "Nieopublikowane", podbija wersję;
                                                 przy pierwszym wydaniu X.Y.Z może równać się bieżącej wersji
  python3 tools/version.py notes [X.Y.Z]         wypisuje opis wersji z changelogu (do GitHub Release)
"""
from __future__ import annotations

import argparse
import datetime
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import changelog  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
PUBSPEC = ROOT / "client" / "pubspec.yaml"
CHANGELOG = ROOT / "CHANGELOG.md"

UNRELEASED = "Nieopublikowane"
SEMVER = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
RE_PUBSPEC = re.compile(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", re.M)
RE_SECTION = re.compile(r"^## \[([^\]]+)\](?: - (\d{4}-\d{2}-\d{2}))?\s*$", re.M)


def fail(msg: str) -> None:
    print(f"BŁĄD: {msg}", file=sys.stderr)
    sys.exit(1)


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def write(path: Path, text: str) -> None:
    path.write_text(text, encoding="utf-8", newline="\n")


def parse(version: str) -> tuple[int, int, int]:
    m = SEMVER.match(version)
    if not m:
        fail(f"'{version}' to nie jest wersja MAJOR.MINOR.PATCH")
    major, minor, patch = (int(g) for g in m.groups())
    if minor > 99 or patch > 99:
        fail(f"'{version}': MINOR i PATCH muszą być < 100 (inaczej versionCode się zderzy)")
    return major, minor, patch


def version_code(version: str) -> int:
    major, minor, patch = parse(version)
    return major * 10000 + minor * 100 + patch


def pubspec_version(text: str) -> tuple[str, int]:
    found = RE_PUBSPEC.findall(text)
    if len(found) != 1:
        fail(f"client/pubspec.yaml: oczekiwano dokładnie jednej linii 'version: X.Y.Z+N', jest {len(found)}")
    name, code = found[0]
    return name, int(code)


def current() -> str:
    return pubspec_version(read(PUBSPEC))[0]


def sections(text: str) -> list[tuple[str, str | None, int, int]]:
    """(nazwa, data, początek treści, koniec treści) dla każdej sekcji ## [..]."""
    marks = list(RE_SECTION.finditer(text))
    out = []
    for i, m in enumerate(marks):
        end = marks[i + 1].start() if i + 1 < len(marks) else len(text)
        out.append((m.group(1), m.group(2), m.end(), end))
    return out


def section_body(text: str, name: str) -> str | None:
    for sec, _date, start, end in sections(text):
        if sec == name:
            return text[start:end].strip()
    return None


def check_errors(pubspec: str, log: str, tag: str | None) -> list[str]:
    """Lista niezgodności między pubspec.yaml, CHANGELOG.md i tagiem (pusta, gdy wszystko gra)."""
    ver, code = pubspec_version(pubspec)
    parse(ver)
    errors = []
    if code != version_code(ver):
        errors.append(f"client/pubspec.yaml: {ver}+{code}, dla {ver} versionCode powinien być {version_code(ver)}")
    names = [s[0] for s in sections(log)]
    if not names or names[0] != UNRELEASED:
        errors.append(f"CHANGELOG.md: pierwsza sekcja musi być ## [{UNRELEASED}]")
    released = [(s[0], s[1]) for s in sections(log) if s[0] != UNRELEASED]
    if released and released[0][0] != ver:
        errors.append(f"CHANGELOG.md: najnowsza wydana sekcja to {released[0][0]}, a wersja to {ver}")
    if tag is not None and not released:
        errors.append("CHANGELOG.md: brak wydanej sekcji, najpierw `version.py bump`")
    for sec, date in released:
        parse(sec)
        if date is None:
            errors.append(f"CHANGELOG.md: sekcja [{sec}] nie ma daty (## [{sec}] - RRRR-MM-DD)")
    if tag is not None and tag != f"v{ver}":
        errors.append(f"tag {tag} nie pasuje do wersji {ver} (oczekiwano v{ver})")
    return errors


def cmd_check(tag: str | None) -> None:
    pubspec, log = read(PUBSPEC), read(CHANGELOG)
    errors = check_errors(pubspec, log, tag)
    if errors:
        for e in errors:
            print(f"BŁĄD: {e}", file=sys.stderr)
        sys.exit(1)
    ver, code = pubspec_version(pubspec)
    released = [s for s in sections(log) if s[0] != UNRELEASED]
    state = "" if released else " (przed pierwszym wydaniem)"
    print(f"OK: wersja {ver} (versionCode {code}) zgodna w client/pubspec.yaml i CHANGELOG.md{state}")


def next_version(old: str, what: str) -> str:
    major, minor, patch = parse(old)
    if what == "major":
        return f"{major + 1}.0.0"
    if what == "minor":
        return f"{major}.{minor + 1}.0"
    if what == "patch":
        return f"{major}.{minor}.{patch + 1}"
    parse(what)
    return what


def release_changelog(log: str, new: str, generated: dict[str, list[str]], today: str) -> str:
    """CHANGELOG.md z nową sekcją [new]: ręczne wpisy z Nieopublikowane + wpisy z PR-ów."""
    body = section_body(log, UNRELEASED)
    if body is None:
        fail(f"CHANGELOG.md nie ma sekcji ## [{UNRELEASED}]")
    text = changelog.render(changelog.merge(changelog.parse_body(body), generated))
    if not text:
        fail("brak zmian do wydania: żadnych scalonych PR-ów od ostatniego tagu ani wpisów w Nieopublikowane")
    for name, _date, start, end in sections(log):
        if name == UNRELEASED:
            return log[:start].rstrip() + f"\n\n## [{new}] - {today}\n\n{text}\n\n" + log[end:].lstrip()
    raise AssertionError("sekcja Nieopublikowane zniknęła")


def cmd_bump(what: str, repo: str | None = None, offline: bool = False) -> None:
    old = current()
    new = next_version(old, what)
    log = read(CHANGELOG)
    first_release = not [s for s in sections(log) if s[0] != UNRELEASED]
    # pierwsze wydanie może opublikować bieżącą wersję (np. 0.0.1) bez podbijania numeru
    if version_code(new) < version_code(old) or (version_code(new) == version_code(old) and not first_release):
        fail(f"nowa wersja {new} musi być wyższa niż {old}")
    generated = {} if offline else changelog.generated_section(repo)
    write(CHANGELOG, release_changelog(log, new, generated, datetime.date.today().isoformat()))
    write(PUBSPEC, RE_PUBSPEC.sub(f"version: {new}+{version_code(new)}", read(PUBSPEC), count=1))
    print(f"{old} -> {new} (versionCode {version_code(new)}).")


def cmd_notes(ver: str | None) -> None:
    ver = ver or current()
    body = section_body(read(CHANGELOG), ver)
    if body is None:
        fail(f"CHANGELOG.md nie ma sekcji [{ver}]")
    print(body)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("current")
    sub.add_parser("code")
    c = sub.add_parser("check")
    c.add_argument("--tag")
    b = sub.add_parser("bump")
    b.add_argument("what")
    b.add_argument("--repo", help="owner/name na GitHubie (domyślnie z GITHUB_REPOSITORY albo origin)")
    b.add_argument("--bez-pr", action="store_true", help="tylko ręczne wpisy, bez pobierania PR-ów")
    n = sub.add_parser("notes")
    n.add_argument("version", nargs="?")
    a = p.parse_args()
    if a.cmd == "current":
        print(current())
    elif a.cmd == "code":
        print(version_code(current()))
    elif a.cmd == "check":
        cmd_check(a.tag)
    elif a.cmd == "bump":
        cmd_bump(a.what, a.repo, a.bez_pr)
    else:
        cmd_notes(a.version)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Podmiana zawartości istniejącego pliku na Dysku Google (debug APK z release.yml, docs/WYDANIE.md).

Plik należy do właściciela, a konto usługi jest tylko jego edytorem: samo nie ma miejsca na Dysku, więc
nie może tworzyć plików. Link do pobrania się nie zmienia. Starsze wersje pliku są usuwane, bo zajmują
miejsce właściciela.

  DRIVE_ACCESS_TOKEN=... python3 tools/drive_upload.py --file-id ID --apk build/psf.apk --description "0.1.0"

Tylko biblioteka standardowa. Token jest w zmiennej, żeby nie było go widać na liście procesów.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any
from urllib.parse import quote

API = "https://www.googleapis.com"
MIME = "application/vnd.android.package-archive"
TIMEOUT_S = 300


def request(token: str, method: str, url: str, data: Any = None, headers: dict[str, str] | None = None) -> tuple[Any, bytes]:
    req = urllib.request.Request(url, data=data, method=method, headers={"Authorization": f"Bearer {token}", **(headers or {})})
    with urllib.request.urlopen(req, timeout=TIMEOUT_S) as res:
        return res.headers, res.read()


def upload(token: str, file_id: str, apk: Path, description: str, api: str = API) -> None:
    """Wysyła plik strumieniem (APK ma ponad 100 MB) i sprawdza rozmiar po stronie Dysku."""
    size = apk.stat().st_size
    path = f"files/{quote(file_id, safe='')}"
    headers, _ = request(token, "PATCH", f"{api}/upload/drive/v3/{path}?uploadType=resumable&fields=size",
        json.dumps({"description": description}).encode(),
        {"Content-Type": "application/json", "X-Upload-Content-Type": MIME, "X-Upload-Content-Length": str(size)})
    with apk.open("rb") as f:
        _, body = request(token, "PUT", headers["Location"], f, {"Content-Type": MIME, "Content-Length": str(size)})
    saved = int(json.loads(body)["size"])
    if saved != size:
        raise ValueError(f"na Dysku jest {saved} B zamiast {size} B")


def delete_old_revisions(token: str, file_id: str, api: str = API) -> int:
    """Usuwa wszystkie wersje pliku poza bieżącą; zwraca ich liczbę."""
    path = f"{api}/drive/v3/files/{quote(file_id, safe='')}"
    current = json.loads(request(token, "GET", f"{path}?fields=headRevisionId")[1])["headRevisionId"]
    revisions = json.loads(request(token, "GET", f"{path}/revisions?pageSize=1000&fields=revisions(id)")[1])["revisions"]
    old = [r["id"] for r in revisions if r["id"] != current]
    for revision in old:
        request(token, "DELETE", f"{path}/revisions/{quote(revision, safe='')}")
    return len(old)


def describe_error(err: Exception) -> str:
    """Krótki opis błędu bez treści odpowiedzi (może zawierać dane konta)."""
    if isinstance(err, urllib.error.HTTPError):
        return f"HTTP {err.code}"
    return str(err) if isinstance(err, ValueError) else type(err).__name__


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    parser.add_argument("--file-id", required=True, help="identyfikator istniejącego pliku na Dysku")
    parser.add_argument("--apk", required=True, type=Path)
    parser.add_argument("--description", default="", help="opis pliku na Dysku, np. wersja i commit")
    args = parser.parse_args(argv)

    token = os.environ.get("DRIVE_ACCESS_TOKEN", "")
    if not token or not args.apk.is_file():
        print("::error::Brak DRIVE_ACCESS_TOKEN albo pliku APK")
        return 1
    try:
        upload(token, args.file_id, args.apk, args.description)
    except Exception as err:  # noqa: BLE001 - każdy błąd kończy job czytelnym komunikatem
        print(f"::error::Nie udało się wysłać APK na Dysk: {describe_error(err)}")
        return 1
    print("APK jest na Dysku.")
    try:
        print(f"Usunięte starsze wersje: {delete_old_revisions(token, args.file_id)}")
    except Exception as err:  # noqa: BLE001 - nowy APK już jest, sprzątanie nie może tego cofnąć
        print(f"::warning::Starsze wersje APK zostały na Dysku: {describe_error(err)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

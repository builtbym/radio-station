"""Tiny AzuraCast API client shared by the scripts in this folder.

Reads two environment variables:
  AZURACAST_URL      e.g. https://YOUR_SERVER  (the hostname your TLS cert covers)
  AZURACAST_API_KEY  an API key from My Account > API Keys in AzuraCast

Standard library only.
"""
from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.request
import uuid


class Client:
    def __init__(self, base: str | None = None, key: str | None = None):
        self.base = (base or os.environ.get("AZURACAST_URL", "")).rstrip("/")
        self.key = key or os.environ.get("AZURACAST_API_KEY", "")
        if not self.base or not self.key:
            sys.exit("Set AZURACAST_URL and AZURACAST_API_KEY first (see docs/).")

    def _send(self, method: str, path: str, body: bytes | None = None, ctype: str | None = None):
        req = urllib.request.Request(f"{self.base}/api{path}", data=body, method=method)
        req.add_header("X-API-Key", self.key)
        req.add_header("Accept", "application/json")
        if ctype:
            req.add_header("Content-Type", ctype)
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                raw = r.read()
        except urllib.error.HTTPError as e:
            sys.exit(f"{method} {path} failed: HTTP {e.code} {e.read()[:500]!r}")
        return json.loads(raw) if raw else None

    def get(self, path: str):
        return self._send("GET", path)

    def post(self, path: str, data: dict | None = None):
        return self._send("POST", path, json.dumps(data or {}).encode(), "application/json")

    def put(self, path: str, data: dict):
        return self._send("PUT", path, json.dumps(data).encode(), "application/json")

    def upload(self, path: str, field: str, filename: str, content: bytes):
        boundary = uuid.uuid4().hex
        body = (
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"{field}\"; "
            f"filename=\"{filename}\"\r\nContent-Type: application/octet-stream\r\n\r\n"
        ).encode() + content + f"\r\n--{boundary}--\r\n".encode()
        return self._send("POST", path, body, f"multipart/form-data; boundary={boundary}")

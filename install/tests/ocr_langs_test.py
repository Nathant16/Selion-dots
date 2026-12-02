#!/usr/bin/env python3
"""Tests for src/scripts/ocr_langs.sh system discovery and GitHub fallbacks."""

import http.server
import json
import os
import subprocess
import tempfile
import threading
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
OCR_SH = REPO_ROOT / "src" / "scripts" / "ocr_langs.sh"


class _StubHandler(http.server.BaseHTTPRequestHandler):
    routes = {}

    def _serve(self, include_body=True):
        spec = self.routes.get(self.path)
        if spec is None:
            self.send_response(404)
            self.end_headers()
            return
        status, body, content_type = spec
        payload = body if isinstance(body, bytes) else body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        if include_body:
            self.wfile.write(payload)

    def do_GET(self):
        self._serve(include_body=True)

    def do_HEAD(self):
        self._serve(include_body=False)

    def log_message(self, format, *args):
        return


def _start_server(routes):
    handler = type("_BoundHandler", (_StubHandler,), {"routes": routes})
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    thread = threading.Thread(target=srv.serve_forever, daemon=True)
    thread.start()
    return srv


class TestOcrLangs(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.data_home = self.root / "data"
        self.cache_home = self.root / "cache"
        self.sys_dir = self.root / "sys_tessdata"
        self.sys_dir.mkdir(parents=True)
        (self.sys_dir / "eng.traineddata").write_bytes(b"ENG" * 600)
        (self.sys_dir / "afr.traineddata").write_bytes(b"AFR" * 500)
        (self.sys_dir / "osd.traineddata").write_bytes(b"OSD" * 400)

    def tearDown(self):
        self.tmp.cleanup()

    def _base_env(self, api_url="", web_url="", models_url=""):
        env = dict(os.environ)
        for key in ("http_proxy", "https_proxy", "all_proxy", "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY"):
            env.pop(key, None)
        env["NO_PROXY"] = "127.0.0.1,localhost"
        env["no_proxy"] = "127.0.0.1,localhost"
        env["XDG_DATA_HOME"] = str(self.data_home)
        env["XDG_CACHE_HOME"] = str(self.cache_home)
        env["OCR_SYS_DIRS"] = str(self.sys_dir)
        env["OCR_API_URL"] = api_url
        env["OCR_WEB_URL"] = web_url
        env["OCR_MODELS_URL"] = models_url
        return env

    def _run(self, args, env, check=True):
        return subprocess.run(
            ["bash", str(OCR_SH), *args],
            env=env,
            capture_output=True,
            text=True,
            check=check,
            timeout=15,
        )

    def _last_json(self, stdout):
        lines = [ln.strip() for ln in stdout.splitlines() if ln.strip()]
        return json.loads(lines[-1])

    def test_api_list_and_system_flags(self):
        srv = _start_server({
            "/api": (
                200,
                json.dumps([
                    {"name": "eng.traineddata", "size": 1000},
                    {"name": "rus.traineddata", "size": 2500},
                    {"name": "equ.traineddata", "size": 500},
                    {"name": "jpn_vert.traineddata", "size": 500},
                ]),
                "application/json",
            ),
        })
        try:
            base = f"http://127.0.0.1:{srv.server_address[1]}"
            res = self._run(["list"], self._base_env(f"{base}/api", f"{base}/web", f"{base}/models"))
            payload = self._last_json(res.stdout)
            self.assertTrue(payload["online"])
            by_code = {item["code"]: item for item in payload["languages"]}
            self.assertNotIn("osd", by_code)
            self.assertNotIn("equ", by_code)
            self.assertNotIn("jpn_vert", by_code)
            self.assertEqual(by_code["eng"]["installed"], True)
            self.assertEqual(by_code["eng"]["system"], True)
            self.assertEqual(by_code["eng"]["removable"], False)
            self.assertEqual(by_code["afr"]["installed"], True)
            self.assertEqual(by_code["afr"]["system"], True)
            self.assertEqual(by_code["afr"]["removable"], False)
            self.assertEqual(by_code["afr"]["size"], 1500)
            self.assertEqual(by_code["rus"]["installed"], False)
            self.assertEqual(by_code["rus"]["system"], False)
        finally:
            srv.shutdown()
            srv.server_close()

    def test_api_403_falls_back_to_web_html(self):
        html = (
            '<html><body>'
            '<a href="/tesseract-ocr/tessdata_fast/blob/main/ukr.traineddata">ukr</a>'
            '<a href="/tesseract-ocr/tessdata_fast/blob/main/deu.traineddata">deu</a>'
            '<a href="/tesseract-ocr/tessdata_fast/blob/main/eng.traineddata">eng</a>'
            '</body></html>'
        )
        srv = _start_server({
            "/api": (403, '{"message":"rate limit exceeded"}', "application/json"),
            "/web": (200, html, "text/html"),
        })
        try:
            base = f"http://127.0.0.1:{srv.server_address[1]}"
            res = self._run(["list"], self._base_env(f"{base}/api", f"{base}/web", f"{base}/models"))
            payload = self._last_json(res.stdout)
            self.assertTrue(payload["online"])
            codes = {item["code"] for item in payload["languages"]}
            self.assertEqual(codes, {"afr", "deu", "eng", "ukr"})
        finally:
            srv.shutdown()
            srv.server_close()

    def test_api_and_web_failure_falls_back_to_bundled_catalog_on_head_ok(self):
        srv = _start_server({
            "/api": (403, "rate limit", "text/plain"),
            "/web": (500, "down", "text/plain"),
            "/models/eng.traineddata": (200, b"ENG", "application/octet-stream"),
        })
        try:
            base = f"http://127.0.0.1:{srv.server_address[1]}"
            res = self._run(["list"], self._base_env(f"{base}/api", f"{base}/web", f"{base}/models"))
            payload = self._last_json(res.stdout)
            self.assertTrue(payload["online"])
            codes = {item["code"] for item in payload["languages"]}
            self.assertGreaterEqual(len(codes), 120)
            self.assertIn("rus", codes)
            self.assertIn("eng", codes)
        finally:
            srv.shutdown()
            srv.server_close()

    def test_offline_returns_installed_system_langs_cleanly(self):
        res = self._run(
            ["list"],
            self._base_env("http://127.0.0.1:1/api", "http://127.0.0.1:1/web", "http://127.0.0.1:1/models"),
        )
        payload = self._last_json(res.stdout)
        self.assertFalse(payload["online"])
        codes = {item["code"]: item for item in payload["languages"]}
        self.assertEqual(set(codes.keys()), {"afr", "eng"})
        self.assertTrue(codes["afr"]["installed"])

    def test_install_symlinks_system_langs_and_remove_guards_eng(self):
        srv = _start_server({
            "/models/rus.traineddata": (200, b"RUS" * 600, "application/octet-stream"),
        })
        try:
            base = f"http://127.0.0.1:{srv.server_address[1]}"
            env = self._base_env("", "", f"{base}/models")
            self._run(["install", "rus"], env)
            user_dir = self.data_home / "serpantinum" / "tessdata"
            self.assertTrue((user_dir / "eng.traineddata").is_symlink())
            self.assertTrue((user_dir / "rus.traineddata").is_file())
            self.assertFalse((user_dir / "rus.traineddata").is_symlink())

            prefix = subprocess.check_output(
                [
                    "bash",
                    "-c",
                    f'source "{OCR_SH}" && ocr_use_user_data && printf "%s" "$TESSDATA_PREFIX"',
                ],
                env=env,
                text=True,
            )
            self.assertEqual(prefix, str(user_dir))
            self.assertTrue((user_dir / "afr.traineddata").is_symlink())

            self._run(["remove", "eng"], env)
            self.assertTrue((user_dir / "eng.traineddata").exists())
            self._run(["remove", "rus"], env)
            self.assertFalse((user_dir / "rus.traineddata").exists())
        finally:
            srv.shutdown()
            srv.server_close()


if __name__ == "__main__":
    unittest.main()

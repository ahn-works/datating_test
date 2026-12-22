#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""sync_trends.py 가 Firestore 를 읽고 쓸 때 서비스계정 Bearer 토큰을 쓰는지 확인한다.

배경: 12/22 기준 sync_trends 가 인증 없이(빈 ?key=) Firestore REST 를 불러
config/api_keys 읽기와 trend_events 쓰기가 전부 403 이었고, 그런데도 워크플로는 초록이었다(0/16 저장).
실행: python -m unittest scripts/test_sync_trends_auth.py  (네트워크·비밀값 필요 없음)
"""
import io
import json
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault("FIRESTORE_WEB_KEY", "")

import sync_trends  # noqa: E402


class _FakeResp(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


class SyncTrendsAuthTest(unittest.TestCase):
    def setUp(self):
        self.calls = []

        def fake_urlopen(req, timeout=None):
            self.calls.append(
                {
                    "url": req.full_url,
                    "method": req.get_method(),
                    "auth": req.get_header("Authorization"),
                }
            )
            return _FakeResp(b'{"fields": {}, "documents": []}')

        self.p1 = mock.patch.object(sync_trends.urllib.request, "urlopen", fake_urlopen)
        self.p2 = mock.patch.object(
            sync_trends,
            "_admin_headers",
            lambda extra=None: {"Authorization": "Bearer TEST", **(extra or {})},
        )
        self.p1.start()
        self.p2.start()

    def tearDown(self):
        self.p1.stop()
        self.p2.stop()

    def test_config_reads_use_bearer_and_no_empty_key(self):
        sync_trends.load_credentials_from_firestore()
        fs = [c for c in self.calls if "firestore.googleapis.com" in c["url"]]
        self.assertEqual(len(fs), 2)
        for c in fs:
            self.assertEqual(c["auth"], "Bearer TEST")
            self.assertNotIn("key=", c["url"])

    def test_trend_events_write_uses_bearer(self):
        sync_trends.sync_to_firestore([{"id": "t1", "title": "x"}])
        writes = [c for c in self.calls if c["method"] == "PATCH"]
        self.assertEqual(len(writes), 1)
        self.assertEqual(writes[0]["auth"], "Bearer TEST")
        self.assertNotIn("key=", writes[0]["url"])

    def test_zero_saved_is_a_failure_not_green(self):
        def boom(req, timeout=None):
            raise OSError("HTTP Error 403: Forbidden")

        with mock.patch.object(sync_trends.urllib.request, "urlopen", boom):
            with self.assertRaises(SystemExit) as cm:
                sync_trends.sync_to_firestore([{"id": "t1", "title": "x"}])
        self.assertNotEqual(cm.exception.code, 0)


if __name__ == "__main__":
    unittest.main()

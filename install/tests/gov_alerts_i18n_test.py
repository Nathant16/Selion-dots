#!/usr/bin/env python3
"""Tests for GovAlerts localization/classification, BtDeviceIcons Nerd glyphs, and 25-locale completeness."""

import json
import re
import unittest
from pathlib import Path

try:
    from PySide6.QtCore import QCoreApplication
    from PySide6.QtQml import QJSEngine
    HAS_PYSIDE6 = True
except ImportError:
    QCoreApplication = None  # type: ignore[assignment]
    QJSEngine = None  # type: ignore[assignment]
    HAS_PYSIDE6 = False

REPO_ROOT = Path(__file__).resolve().parents[2]
GOV_LIB_JS = REPO_ROOT / "src" / "quickshell" / "singletons" / "environment" / "GovAlertsLib.js"
BT_ICONS_JS = REPO_ROOT / "src" / "quickshell" / "network" / "BtDeviceIcons.js"
LANG_DIR = REPO_ROOT / "src" / "assets" / "languages"

EXPECTED_LANGS = {
    "ar", "az", "bg", "bn", "de", "en", "es", "fa", "fr", "hi", "hr", "hy", "id",
    "it", "ja", "ko", "nl", "pl", "pt", "ru", "sr", "tr", "ua", "vi", "zh", "zh_tw",
}


def load_js_engine(path: Path) -> QJSEngine:
    src = path.read_text(encoding="utf-8")
    src = "\n".join(line for line in src.splitlines() if not line.strip().startswith(".pragma"))
    engine = QJSEngine()
    res = engine.evaluate(src)
    if res.isError():
        raise RuntimeError(f"Failed evaluating {path}: {res.toString()}")
    return engine


def flatten(d, prefix=""):
    out = {}
    for k, v in d.items():
        key = f"{prefix}.{k}" if prefix else k
        if isinstance(v, dict):
            out.update(flatten(v, key))
        else:
            out[key] = v
    return out


class TestGovAlertsAndLocaleCompleteness(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.locales = {
            p.stem: flatten(json.loads(p.read_text(encoding="utf-8")))
            for p in sorted(LANG_DIR.glob("*.json"))
        }
        if not HAS_PYSIDE6:
            return
        cls._app = QCoreApplication.instance() or QCoreApplication([])
        cls.gov_engine = load_js_engine(GOV_LIB_JS)
        cls.bt_engine = load_js_engine(BT_ICONS_JS)
        cls.gov_engine.evaluate(f"var ALL_LOCALES = {json.dumps(cls.locales, ensure_ascii=False)};")
        cls.gov_engine.evaluate(
            """
            function testTranslate(lang) {
                var dict = ALL_LOCALES[lang] || ALL_LOCALES["en"];
                return function(k, fb) {
                    if (dict[k] !== undefined) return dict[k];
                    if (ALL_LOCALES["en"][k] !== undefined) return ALL_LOCALES["en"][k];
                    return fb !== undefined ? fb : k;
                };
            }
            """
        )

    def _localize(self, alert_obj, pref_lang):
        if not HAS_PYSIDE6:
            self.skipTest("PySide6 not installed")
        js_alert = json.dumps(alert_obj, ensure_ascii=False)
        res = self.gov_engine.evaluate(
            f"localizeDelivery({js_alert}, {json.dumps(pref_lang)}, testTranslate({json.dumps(pref_lang)}))"
        )
        self.assertFalse(res.isError(), res.toString())
        return {
            "hazard": res.property("hazard").toString(),
            "kind": res.property("kind").toString(),
            "title": res.property("title").toString(),
            "body": res.property("body").toString(),
        }

    def test_russian_body_inside_english_tagged_cap_translates_under_en(self):
        # Real Hydromet Russia CAP payload: lang='en', headline='Wind', description='местами порывы до 17 м/с'
        out = self._localize(
            {
                "hazard": "wind",
                "severity": "moderate",
                "lang": "en",
                "title": "Wind",
                "body": "местами порывы до 17 м/с\nweb@mecom.ru",
                "event": "Wind",
                "headline": "Wind",
                "description": "местами порывы до 17 м/с",
                "senderName": "web@mecom.ru",
            },
            "en",
        )
        self.assertEqual(out["title"], "Wind")
        self.assertEqual(out["body"], "Strong damaging winds expected.\nweb@mecom.ru")
        self.assertIsNone(re.search(r"[\u0400-\u04FF]", out["body"]))

    def test_other_dangers_black_ice_upgrades_to_ice_and_localizes(self):
        out = self._localize(
            {
                "hazard": "generic",
                "severity": "moderate",
                "lang": "en",
                "title": "Other dangers",
                "body": "на дорогах гололедица\nweb@mecom.ru",
                "event": "Other dangers",
                "headline": "Other dangers",
                "description": "на дорогах гололедица",
                "senderName": "web@mecom.ru",
            },
            "en",
        )
        self.assertEqual(out["hazard"], "ice")
        self.assertEqual(out["kind"], "gov_moderate_ice")
        self.assertEqual(out["title"], "Ice")
        self.assertEqual(out["body"], "Icy roads and freezing rain expected.\nweb@mecom.ru")

        # Also verifies evalCap classifies directly from info.description
        cap_json = json.dumps(
            {
                "identifier": "ru.cap.ice.1",
                "msgType": "Alert",
                "status": "Actual",
                "scope": "Public",
                "sent": "2026-11-30T00:00:00Z",
                "info": [
                    {
                        "language": "en",
                        "category": "Met",
                        "event": "Other dangers",
                        "severity": "Moderate",
                        "headline": "Other dangers",
                        "description": "на дорогах гололедица",
                        "expires": "2099-01-01T00:00:00Z",
                    }
                ],
            },
            ensure_ascii=False,
        )
        ev = self.gov_engine.evaluate(
            f"evalCap(capFromJson({cap_json}), {{ now: Date.parse('2026-11-30T01:00:00Z'), trustGeo: true, lang: 'en', src: 'kde', rank: 1 }}).alerts[0].hazard"
        )
        self.assertFalse(ev.isError(), ev.toString())
        self.assertEqual(ev.toString(), "ice")

    def test_russian_alert_localizes_under_en_and_all_24_other_languages(self):
        ru_alert = {
            "hazard": "snow",
            "severity": "severe",
            "lang": "ru",
            "title": "Снег (Сильная)",
            "body": "местами метели\nГидрометцентр",
            "event": "Снег",
            "headline": "Снег",
            "description": "местами метели",
            "senderName": "Гидрометцентр",
        }
        en_out = self._localize(ru_alert, "en")
        self.assertEqual(en_out["title"], "Snow (Severe)")
        self.assertEqual(en_out["body"], "Heavy snow and blizzard conditions expected.")
        self.assertIsNone(re.search(r"[\u0400-\u04FF]", en_out["title"] + en_out["body"]))

        # Under native ru, keeps official Russian CAP text + agency
        ru_out = self._localize(ru_alert, "ru")
        self.assertEqual(ru_out["title"], "Снег (Сильная)")
        self.assertIn("местами метели", ru_out["body"])

        # Under all non-Russian locales, translates body away from English/Russian fallback
        for code in sorted(EXPECTED_LANGS - {"ru", "en"}):
            with self.subTest(lang=code):
                res = self._localize(ru_alert, code)
                self.assertEqual(res["body"], self.locales[code]["gov_alerts.hazard_body.snow"])
                if code not in {"ua", "bg", "sr"}:
                    self.assertIsNone(re.search(r"[\u0400-\u04FF]", res["title"] + res["body"]))

    def test_all_25_locales_complete_and_no_english_leftovers(self):
        self.assertEqual(set(self.locales.keys()), EXPECTED_LANGS)
        en = self.locales["en"]
        for code, cur in self.locales.items():
            with self.subTest(lang=code):
                self.assertEqual(set(cur.keys()), set(en.keys()))
                if code == "en":
                    continue
                for k, v in en.items():
                    if k.startswith("gov_alerts.hazard_body."):
                        self.assertNotEqual(cur[k], v, f"{code}.{k} still English")
                    if k.startswith("guide.osd.note_reminder_duration."):
                        self.assertNotEqual(cur[k], v, f"{code}.{k} still English")
                    if k.startswith("network.bt.") and k != "network.bt.profile_a2dp":
                        if k == "network.bt.profile_hfp" and code in {"de", "id", "nl", "pt"}:
                            continue
                        self.assertNotEqual(cur[k], v, f"{code}.{k} still English")
                    if k.startswith("quickactions.notes."):
                        if (code == "fr" and k == "quickactions.notes.title") or (code == "nl" and k == "quickactions.notes.recent"):
                            continue
                        self.assertNotEqual(cur[k], v, f"{code}.{k} still English")

    @unittest.skipUnless(HAS_PYSIDE6, "PySide6 not installed")
    def test_bt_device_icons_return_only_nerd_font_glyphs(self):
        cases = [
            ("audio-headphones", "CMF Buds Pro 2", "󰋋"),
            ("audio-headset", "HyperX Cloud Headset", "󰋎"),
            ("audio-card", "JBL Flip 6 Speaker", "󰓃"),
            ("phone", "Pixel 9", "󰄜"),
            ("input-mouse", "MX Master 3S", "󰍽"),
            ("input-keyboard", "Keychron K3 Keyboard", "󰌌"),
            ("input-gaming", "Xbox Wireless Controller", "󰖺"),
            ("", "Unknown Gadget", "󰂯"),
        ]
        emoji_rx = re.compile(r"[\U0001F300-\U0001FAFF\u2328\uFE0F]")
        for icon_type, name, expected in cases:
            out = self.bt_engine.evaluate(
                f"deviceIcon({json.dumps(icon_type)}, {json.dumps(name)})"
            ).toString()
            self.assertEqual(out, expected)
            self.assertIsNone(emoji_rx.search(out))


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Tests for wallpaper color extraction, monochrome detection, and v2 re-indexing."""

import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

try:
    from PIL import Image
    HAS_PIL = True
except ImportError:
    HAS_PIL = False

REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT_PATH = REPO_ROOT / "src" / "scripts" / "wallpaper" / "recursive_index.py"


def _load_recursive_index():
    spec = importlib.util.spec_from_file_location("recursive_index", SCRIPT_PATH)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Failed to load {SCRIPT_PATH}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


recursive_index = _load_recursive_index()


class TestWallpaperColorBuckets(unittest.TestCase):
    def test_neutral_and_near_black_tints_stay_monochrome(self):
        # Regression: slight RGB channel differences on dark/gray wallpapers used to
        # trigger s >= 0.05 and leak into Orange/Blue/Yellow/Green/Red.
        neutrals = [
            "#272523",  # formerly Orange (S=10.3%, d=4/255)
            "#4f5155",  # formerly Blue (S=7.1%)
            "#141516",  # formerly Blue (S=9.1%, V=8.6%)
            "#2a2a27",  # formerly Yellow (S=7.1%)
            "#4b4f4a",  # formerly Green (S=6.3%)
            "#6d6664",  # formerly Red (S=8.3%)
            "#dadcd5",  # light gray
            "#050609",  # near-black
        ]
        for hx in neutrals:
            with self.subTest(hex=hx):
                self.assertEqual(recursive_index.get_color_bucket(hx), "Monochrome")

    def test_vivid_colors_map_to_expected_buckets(self):
        cases = [
            ("#be4e57", "Red"),
            ("#cf3028", "Red"),
            ("#d67a29", "Orange"),
            ("#d8c820", "Yellow"),
            ("#32a852", "Green"),
            ("#797f4c", "Green"),
            ("#1e90ff", "Blue"),
            ("#3f237d", "Purple"),
            ("#d75d8a", "Pink"),
        ]
        for hx, expected in cases:
            with self.subTest(hex=hx, expected=expected):
                self.assertEqual(recursive_index.get_color_bucket(hx), expected)

    @unittest.skipUnless(HAS_PIL, "Pillow required for synthetic image extraction tests")
    def test_dominant_accent_beats_1x1_washout_and_upgrades_stale_core_cache(self):
        with tempfile.TemporaryDirectory() as tmp:
            src_dir = Path(tmp) / "walls"
            cache_dir = Path(tmp) / "cache"
            run_dir = Path(tmp) / "run"
            src_dir.mkdir()
            cache_dir.mkdir()
            run_dir.mkdir()

            gray_img = src_dir / "gray.png"
            split_img = src_dir / "split.png"

            # Pure monochrome dark-tinted image (#272523)
            Image.new("RGB", (64, 64), (39, 37, 35)).save(gray_img)

            # Dark/neutral backdrop with a vibrant blue-cyan corner (~25% area)
            im = Image.new("RGB", (64, 64), (35, 35, 40))
            for y in range(32):
                for x in range(32):
                    im.putpixel((x, y), (30, 144, 255))
            im.save(split_img)

            stale_core_items = [
                {
                    "fileName": "gray.png",
                    "filePath": str(gray_img),
                    "fileUrl": f"file://{gray_img}",
                    "isVideo": False,
                    "posterPath": "",
                    "posterUrl": "",
                    "hex": "#272523",
                    "bucket": "Orange",
                    "mtime": int(gray_img.stat().st_mtime),
                    "size": int(gray_img.stat().st_size),
                },
                {
                    "fileName": "split.png",
                    "filePath": str(split_img),
                    "fileUrl": f"file://{split_img}",
                    "isVideo": False,
                    "posterPath": "",
                    "posterUrl": "",
                    "hex": "#22344f",
                    "bucket": "Monochrome",
                    "mtime": int(split_img.stat().st_mtime),
                    "size": int(split_img.stat().st_size),
                },
            ]

            with mock.patch.object(recursive_index, "index_subdir_with_core", return_value=stale_core_items):
                out = recursive_index.build_recursive_index(str(src_dir), str(cache_dir), str(run_dir), True)

            by_name = {it["fileName"]: it for it in out["items"]}
            self.assertEqual(by_name["gray.png"]["bucket"], "Monochrome")
            self.assertEqual(by_name["split.png"]["bucket"], "Blue")
            self.assertEqual(out["colorVersion"], recursive_index.COLOR_ALGO_VERSION)
            self.assertTrue((cache_dir / f"color_index_v{recursive_index.COLOR_ALGO_VERSION}.json").is_file())


if __name__ == "__main__":
    unittest.main()

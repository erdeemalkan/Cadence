import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src" / "python"))
from cadence_core import is_hidden, sanitize_prefix, scan_media


class TestCadenceCore(unittest.TestCase):
    def test_is_hidden(self) -> None:
        self.assertTrue(is_hidden(".DS_Store"))
        self.assertFalse(is_hidden("photo.png"))

    def test_sanitize_prefix(self) -> None:
        self.assertEqual(sanitize_prefix(""), "")
        self.assertEqual(sanitize_prefix("   "), "")
        self.assertEqual(sanitize_prefix("Trip:2026/A*"), "Trip2026A ")

    def test_scan_media(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "a.jpg").write_bytes(b"img")
            (root / "b.png").write_bytes(b"img")
            (root / "c.mp4").write_bytes(b"vid")
            (root / ".hidden.jpg").write_bytes(b"img")
            sub = root / "nested"
            sub.mkdir()
            (sub / "d.mov").write_bytes(b"vid")
            photos, videos = scan_media(str(root))
            self.assertEqual((photos, videos), (2, 2))


if __name__ == "__main__":
    unittest.main()

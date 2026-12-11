"""web_engine_preset.py 자동 테스트."""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import web_engine_preset as use_template  # noqa: E402

CFG = 'custom_template/debug=""\ncustom_template/release=""\nvariant/extensions_support=false\n'


class UseTemplateTest(unittest.TestCase):
	def test_release_only(self):
		out = use_template.use_template(CFG, "/home/runner/web-engine/a.zip")
		self.assertIn('custom_template/release="/home/runner/web-engine/a.zip"', out)
		self.assertIn('custom_template/debug=""', out)

	def test_real_preset_has_one_line(self):
		cfg = pathlib.Path(__file__).resolve().parents[1] / "export_presets.cfg"
		out = use_template.use_template(cfg.read_text(encoding="utf-8"), "/x.zip")
		self.assertIn('custom_template/release="/x.zip"', out)

	def test_missing_line(self):
		with self.assertRaises(ValueError):
			use_template.use_template("abc\n", "/x.zip")


if __name__ == "__main__":
	unittest.main()

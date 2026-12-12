"""tools/toss_build.py 확인: PWA 파일을 빼고, index.html에 토스 표시·연결 파일을 넣고, eval이 있으면 실패한다"""
import pathlib
import tempfile
import unittest

import toss_build

HTML = """<!DOCTYPE html>
<html lang="ko">
	<head>
		<meta charset="utf-8">
		<link rel="apple-touch-startup-image" media="(device-width: 375px)" href="pwa/startup_375x667@2.png">
		<link rel="manifest" href="index.manifest.json">
		<link rel="apple-touch-icon" href="index.apple-touch-icon.png"/>
	</head>
	<body>
		<div id="loading"></div>
		<script>
window.swipeWeb = {};
		</script>
		<script src="index.js"></script>
		<script>
const engine = 1;
		</script>
	</body>
</html>
"""


class TossBuildTest(unittest.TestCase):
	def setUp(self):
		self.tmp = tempfile.TemporaryDirectory()
		base = pathlib.Path(self.tmp.name)
		self.src = base / "web"
		(self.src / "music").mkdir(parents=True)
		(self.src / "pwa").mkdir()
		(self.src / "index.html").write_text(HTML, encoding="utf-8")
		for name in ["index.js", "index.wasm", "index.pck", "index.audio.worklet.js", "index.service.worker.js",
				"index.manifest.json", "index.offline.html", "index.apple-touch-icon.png", ".gdignore"]:
			(self.src / name).write_text("x", encoding="utf-8")
		(self.src / "music" / "bgm.ogg").write_text("ogg", encoding="utf-8")
		(self.src / "pwa" / "icon_512.png").write_text("png", encoding="utf-8")
		self.bridge = base / "toss_bridge.js"
		self.bridge.write_text("window.swipeToss={};", encoding="utf-8")
		self.out = base / "bundle"

	def tearDown(self):
		self.tmp.cleanup()

	def test_PWA_파일을_빼고_복사(self):
		files = toss_build.build(self.src, self.out, self.bridge)
		self.assertEqual(files, ["index.apple-touch-icon.png", "index.audio.worklet.js", "index.html", "index.js",
			"index.pck", "index.wasm", "music/bgm.ogg", "toss_bridge.js"])

	def test_index_html에_토스_표시와_연결_파일을_게임_스크립트_앞에(self):
		toss_build.build(self.src, self.out, self.bridge)
		html = (self.out / "index.html").read_text(encoding="utf-8")
		self.assertNotIn("manifest", html)
		self.assertNotIn("apple-touch-startup-image", html)
		self.assertIn("apple-touch-icon", html)
		mark = html.index("window.swipeTossBuild = true")
		self.assertLess(mark, html.index('<script src="toss_bridge.js">'))
		self.assertLess(html.index('<script src="toss_bridge.js">'), html.index("window.swipeWeb"))
		self.assertEqual(html.count("toss_bridge.js"), 1)

	def test_다시_만들면_지난_묶음을_바꿈(self):
		toss_build.build(self.src, self.out, self.bridge)
		(self.out / "old.txt").write_text("x", encoding="utf-8")
		toss_build.build(self.src, self.out, self.bridge)
		self.assertFalse((self.out / "old.txt").exists())
		self.assertEqual((self.out / "index.html").read_text(encoding="utf-8").count("swipeTossBuild"), 1)

	def test_토스_묶음이_아닌_폴더는_지우지_않음(self):
		self.out.mkdir()
		(self.out / "keep.txt").write_text("x", encoding="utf-8")
		with self.assertRaises(SystemExit):
			toss_build.build(self.src, self.out, self.bridge)
		self.assertTrue((self.out / "keep.txt").exists())

	def test_eval이_있으면_실패(self):
		(self.src / "index.js").write_text("var a=1;var b=eval (x);", encoding="utf-8")
		with self.assertRaises(SystemExit) as e:
			toss_build.build(self.src, self.out, self.bridge)
		self.assertIn("index.js", str(e.exception))

	def test_new_Function도_실패(self):
		self.bridge.write_text("var f=new Function('return 1');", encoding="utf-8")
		with self.assertRaises(SystemExit):
			toss_build.build(self.src, self.out, self.bridge)

	def test_간접_eval과_Function_생성자도_실패(self):
		for code in ['var g=eval;g(x)', 'var f=Function("return 1")']:
			(self.src / "index.js").write_text(code, encoding="utf-8")
			with self.assertRaises(SystemExit):
				toss_build.build(self.src, self.out, self.bridge)

	def test_원본_안에_만들지_않음(self):
		with self.assertRaises(SystemExit):
			toss_build.build(self.src, self.src / "toss", self.bridge)

	def test_eval_ret_같은_이름은_괜찮음(self):
		(self.src / "index.js").write_text("var eval_ret=null;godot_js_eval(1);x.Function(1);typeof y==\"function\";", encoding="utf-8")
		toss_build.build(self.src, self.out, self.bridge)

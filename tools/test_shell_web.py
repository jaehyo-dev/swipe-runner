"""웹 셸 함수 모음(web/shell.html window.swipeWeb)과 게임 쪽 부르는 자리의 짝을 확인한다 (v0.13.0).

앱인토스 검수(밖에서 받은 코드 실행 금지, 예: eval) 때문에 게임은 JavaScriptBridge.eval을 쓰지 않고
셸에 정해 둔 함수만 부른다. 확인: 게임 코드에 eval이 없는가, 게임이 부르는 이름이 셸에 모두 있는가,
셸 함수가 예전 eval 글과 같은 일을 하는가(가짜 브라우저로 Node에서).
"""
import json
import pathlib
import re
import shutil
import subprocess
import unittest

from test_web_music import shell_web_js

ROOT = pathlib.Path(__file__).resolve().parent.parent


def gd_files():
    return sorted([*ROOT.glob("scripts/**/*.gd"), *ROOT.glob("tools/*.gd"), *ROOT.glob("tests/*.gd")])


def code_lines(path):
    """주석(#, ##)을 뺀 코드 줄"""
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.lstrip().startswith("#"):
            yield line


def shell_methods():
    return set(re.findall(r"^\t\t(\w+)\(", shell_web_js(), re.M))


class ShellWebNamesTest(unittest.TestCase):
    def test_게임_코드는_JavaScriptBridge_eval을_쓰지_않음(self):
        found = [f"{p.relative_to(ROOT)}: {line.strip()}" for p in gd_files() for line in code_lines(p) if "JavaScriptBridge.eval" in line]
        self.assertEqual(found, [])

    def test_게임이_부르는_셸_함수가_모두_있음(self):
        called = set()
        for p in gd_files():
            text = "\n".join(code_lines(p))
            called |= set(re.findall(r"WebJs\.api\(\)\.(\w+)\(", text))
        web_js = "\n".join(code_lines(ROOT / "scripts/logic/web_js.gd"))
        called |= set(re.findall(r"\bjs\.(\w+)\(", web_js))
        self.assertGreater(len(called), 15)
        self.assertEqual(sorted(called - shell_methods()), [])

    def test_셸에는_eval과_new_Function이_없음(self):
        text = (ROOT / "web/shell.html").read_text(encoding="utf-8")
        code = "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("//"))
        self.assertIsNone(re.search(r"\beval\s*\(|new\s+Function\b", code))


    def test_셸_함수_이름이_Godot_Object_함수와_겹치지_않음(self):
        # JavaScriptObject에서 js.set(...)처럼 부르면 Godot Object.set이 먼저 불려 JS 함수에 닿지 않는다
        godot = {"set", "get", "call", "callv", "connect", "disconnect", "emit_signal", "free", "notification",
            "has_method", "get_class", "is_class", "set_meta", "get_meta", "to_string", "get_script", "set_script",
            "set_deferred", "call_deferred", "get_property_list", "get_method_list", "reference", "unreference",
            "set_indexed", "get_indexed", "property_can_revert", "tr", "can_translate_messages"}
        self.assertEqual(sorted(shell_methods() & godot), [])

HARNESS = r"""
const out = {};
const copied = [];
const shared = [];
let coarse = true;
globalThis.location = { search: '?seed=42&quiet&skin=', href: 'https://example.test/game/index.html' };
globalThis.window = { devicePixelRatio: 3, isSecureContext: true };
globalThis.matchMedia = () => ({ matches: coarse });
globalThis.performance = { now: () => 123.5 };
const vibrations = [];
// Node 21+는 navigator가 읽기 전용 전역이라 새로 정의한다
Object.defineProperty(globalThis, 'navigator', { configurable: true, value: {
  share: (d) => { shared.push(d); return Promise.resolve(); },
  clipboard: { writeText: (t) => { copied.push(t); return Promise.resolve(); } },
  vibrate: (p) => vibrations.push(p),
} });
(0, eval)(JS);  // 테스트 도구 안에서만 셸 글을 돌린다
const w = window.swipeWeb;
out.query = [w.query('seed'), w.query('skin'), w.query('none'), w.has('quiet'), w.has('none')];
out.base = w.musicBase();
out.phone = w.phone();
out.dpr = w.dpr();
w.setValue('lowRate', true); w.mark('gameReady'); w.setValue('gamePrep', 0.25);
out.values = [window.lowRate, window.gameReady, window.gamePrep];
w.probe('a'); w.probe('b');
out.probe = window.gameProbe;
w.draw('1,2,3,4,5,6,7');
out.draw = window.gameDraw;
window.gameFrames = [16.6, 16.7]; window.gameWork = [3, 4];
out.frames = w.takeFrames();
out.empty = w.takeFrames();
window.gameFrames = [1]; window.gameWork = [2];
w.clearFrames(false); out.keepWork = [window.gameFrames.length, window.gameWork.length];
w.clearFrames(true); out.clearWork = window.gameWork.length;
out.pwa = [w.pwaState(), w.pwaInsets()];
w.pwaAct('close');
out.share = [w.share('DAILY #1 — 10', 'https://u/'), w.share('글만', '')];
coarse = false;
out.copy = w.share('PC', 'https://u/');
out.shared = shared; out.copied = copied;
out.vibrate = w.canVibrate();
w.vibrate('[30,50,40]');
out.vibrations = vibrations;
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node 없음")
class ShellWebBehaviorTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        script = "const JS = " + json.dumps(shell_web_js()) + ";\n" + HARNESS
        done = subprocess.run(["node", "-e", script], capture_output=True, text=True, check=True)
        cls.r = json.loads(done.stdout)

    def test_주소_값과_기기_정보(self):
        self.assertEqual(self.r["query"], ["42", "", "", True, False])
        self.assertEqual(self.r["base"], "https://example.test/game/music/")
        self.assertTrue(self.r["phone"])
        self.assertEqual(self.r["dpr"], 3)

    def test_측정_값(self):
        self.assertEqual(self.r["values"], [True, 123.5, 0.25])
        self.assertEqual(self.r["probe"], ["a", "b"])
        self.assertEqual(self.r["draw"], [1, 2, 3, 4, 5, 6, 7])

    def test_프레임_간격을_꺼내면_비워짐(self):
        self.assertEqual(self.r["frames"], "16.6,16.7;3,4")
        self.assertEqual(self.r["empty"], ";")
        self.assertEqual(self.r["keepWork"], [0, 1])
        self.assertEqual(self.r["clearWork"], 0)

    def test_홈_화면_앱이_없으면_빈_값(self):
        self.assertEqual(self.r["pwa"], ["", ""])

    def test_공유는_휴대폰이면_공유_창_아니면_복사_주소가_없으면_글만(self):
        self.assertEqual(self.r["share"], ["share", "share"])
        self.assertEqual(self.r["shared"], [{"text": "DAILY #1 — 10", "url": "https://u/"}, {"text": "글만"}])
        self.assertEqual(self.r["copy"], "copy")
        self.assertEqual(self.r["copied"], ["PC https://u/"])

    def test_진동_패턴(self):
        self.assertTrue(self.r["vibrate"])
        self.assertEqual(self.r["vibrations"], [[30, 50, 40]])

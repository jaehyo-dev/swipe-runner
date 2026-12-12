"""tools/web_engine/no_eval.py 확인: 엔진 godot_js_eval에서 eval을 빼고, 여러 번 돌려도 같고, 자리를 못 찾으면 실패한다"""
import pathlib
import re
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "web_engine"))
import no_eval  # noqa: E402

# Godot 4.7.2-stable platform/web/js/libs/library_godot_javascript_singleton.js의 해당 부분
SAMPLE = """const GodotEval = {
	godot_js_eval__deps: ['$GodotRuntime'],
	godot_js_eval__sig: 'iiiiiii',
	godot_js_eval: function (p_js, p_use_global_ctx, p_union_ptr, p_byte_arr, p_byte_arr_write, p_callback) {
		const js_code = GodotRuntime.parseString(p_js);
		let eval_ret = null;
		try {
			if (p_use_global_ctx) {
				// indirect eval call grants global execution context
				const global_eval = eval; // eslint-disable-line no-eval
				eval_ret = global_eval(js_code);
			} else {
				eval_ret = eval(js_code); // eslint-disable-line no-eval
			}
		} catch (e) {
			GodotRuntime.error(e);
		}

		switch (typeof eval_ret) {
		case 'boolean':
			return 1; // BOOL
		}
		return 0; // NIL
	},
};
"""


class NoEvalTest(unittest.TestCase):
	def test_eval을_빼고_나머지는_그대로(self):
		out = no_eval.patch(SAMPLE)
		self.assertIsNone(re.search(r"\beval\s*\(|=\s*eval\b", out))
		self.assertIn("JavaScriptBridge.eval은 이 빌드에서 쓰지 않는다", out)
		self.assertIn("switch (typeof eval_ret)", out)
		self.assertIn("godot_js_eval__sig", out)

	def test_여러_번_돌려도_같음(self):
		once = no_eval.patch(SAMPLE)
		self.assertEqual(no_eval.patch(once), once)

	def test_자리를_못_찾으면_실패(self):
		with self.assertRaises(SystemExit):
			no_eval.patch(SAMPLE.replace("let eval_ret = null;", "let eval_ret;"))

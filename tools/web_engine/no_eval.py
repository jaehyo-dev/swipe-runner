"""웹 엔진에서 JavaScriptBridge.eval(godot_js_eval)의 eval을 빼는 소스 패치 (v0.13.0).

앱인토스 검수는 밖에서 받은 코드를 실행하는 기능(예: eval)을 금지한다. 게임은 eval을 쓰지 않고
셸에 정해 둔 함수(web/shell.html window.swipeWeb)만 부르지만, 엔진 godot.js 안에 eval 글자가 남아
검사에 걸릴 수 있어 함수 몸체를 '쓰지 않는다'는 오류만 내는 것으로 바꾼다.
SCons 옵션 javascript_eval=no는 get_interface·create_callback까지 빼서 쓸 수 없다.

사용: python3 tools/web_engine/no_eval.py godot소스폴더
여러 번 돌려도 같다. 엔진 소스가 바뀌어 고칠 자리를 못 찾으면 실패한다(조용히 넘어가지 않는다).
"""
import pathlib
import re
import sys

LIB = "platform/web/js/libs/library_godot_javascript_singleton.js"
MARK = "// swipe-pulse: eval 뺌"
# godot_js_eval 함수 첫 줄부터 eval이 들어 있는 try/catch 끝까지
BODY = re.compile(
	r"(\tgodot_js_eval: function \(p_js, p_use_global_ctx, p_union_ptr, p_byte_arr, p_byte_arr_write, p_callback\) \{\n)"
	r"\t\tconst js_code = GodotRuntime\.parseString\(p_js\);\n"
	r"\t\tlet eval_ret = null;\n"
	r"\t\ttry \{\n.*?\t\t\} catch \(e\) \{\n\t\t\tGodotRuntime\.error\(e\);\n\t\t\}\n",
	re.S,
)
STUB = (
	"\t\t" + MARK + " (앱인토스 검수: 밖에서 받은 코드 실행 금지)\n"
	"\t\tlet eval_ret = null;  // 아래 분기가 다시 넣는 자리가 있어 원본처럼 let\n"
	"\t\tGodotRuntime.error('JavaScriptBridge.eval은 이 빌드에서 쓰지 않는다');\n"
)


def patch(text):
	"""고친 글을 돌려준다. 이미 고쳤으면 그대로"""
	if MARK in text:
		return text
	new, n = BODY.subn(lambda m: m.group(1) + STUB, text)
	if n != 1:
		raise SystemExit(f"no_eval: {LIB}에서 godot_js_eval 몸체를 찾지 못함 (엔진 버전이 바뀌었나?)")
	if re.search(r"\beval\s*\(", new):
		raise SystemExit("no_eval: 고친 뒤에도 eval( 이 남아 있음")
	return new


def main(src):
	path = pathlib.Path(src) / LIB
	text = path.read_text(encoding="utf-8")
	new = patch(text)
	if new != text:
		path.write_text(new, encoding="utf-8")
	print(f"no_eval: {path} {'고침' if new != text else '이미 고쳐져 있음'}")


if __name__ == "__main__":
	main(sys.argv[1] if len(sys.argv) > 1 else ".")

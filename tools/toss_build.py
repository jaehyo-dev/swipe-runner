#!/usr/bin/env python3
"""웹 내보내기 결과로 앱인토스(토스 앱 안 미니앱) 묶음 폴더를 만든다 (v0.13.0).

  python3 tools/toss_build.py build/web web/toss/bundle [web/toss/dist/toss_bridge.js]

내보내기·music/ 복사 뒤에 실행한다(pwa_build.py 앞이든 뒤든 된다). 그다음 web/toss에서 `npx ait build`가
이 폴더를 그대로 묶어 .ait를 만든다(web/toss/apps-in-toss.config.mjs의 webBundleDir).
1) 홈 화면 앱(PWA) 파일은 빼고 복사한다: 토스 앱 안에서는 설치·오프라인 저장을 쓰지 않는다
2) index.html: manifest·아이폰 시작 화면 링크를 빼고, 게임 스크립트 앞에 토스 표시(window.swipeTossBuild)와
   토스 연결 파일(toss_bridge.js, window.swipeToss)을 넣는다
3) 검수(밖에서 받은 코드 실행 금지, 예: eval): 묶음의 html·js에 eval( 이나 new Function이 있으면 실패한다
표준 라이브러리만 쓴다.
"""
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BRIDGE = ROOT / "web" / "toss" / "dist" / "toss_bridge.js"
SKIP_FILES = {"index.service.worker.js", "index.manifest.json", "index.offline.html", ".gdignore", ".nojekyll"}
SKIP_DIRS = {"pwa", "versions", "licenses"}
MARK = "window.swipeTossBuild = true"
INJECT = f"<script>{MARK};</script>\n\t\t<script src=\"toss_bridge.js\"></script>\n\t\t"
# eval(…), 간접 참조(x = eval), Function 생성자(new Function, Function(…))
FORBIDDEN = re.compile(r"\beval\s*\(|=\s*eval\b|\bnew\s+Function\b|(?<![\w.$])Function\s*\(")


def toss_html(text):
	"""index.html을 토스용으로 바꾼다"""
	text = re.sub(r"[ \t]*<link rel=\"manifest\"[^>]*>\n?", "", text)
	text = re.sub(r"[ \t]*<link rel=\"apple-touch-startup-image\"[^>]*>\n?", "", text)
	# 맨 처음 실행되는 인라인 스크립트(<script> 그대로) 앞
	at = text.find("<script>")
	if at < 0:
		raise SystemExit("toss_build: index.html에서 <script>를 찾지 못함")
	return text[:at] + INJECT + text[at:]


def forbidden_code(out):
	"""eval·new Function이 들어 있는 파일 (묶음 기준 경로)"""
	found = []
	for path in sorted(out.rglob("*")):
		if path.suffix in (".js", ".html", ".mjs") and FORBIDDEN.search(path.read_text(encoding="utf-8", errors="replace")):
			found.append(str(path.relative_to(out)))
	return found


def build(src, out, bridge):
	if not (src / "index.html").is_file() or not (src / "index.wasm").is_file():
		raise SystemExit(f"toss_build: {src}에 웹 내보내기 결과(index.html, index.wasm)가 없음")
	if not bridge.is_file():
		raise SystemExit(f"toss_build: 토스 연결 파일 {bridge}가 없음 (web/toss에서 npm run build)")
	src_abs, out_abs = src.resolve(), out.resolve()
	if src_abs == out_abs or src_abs in out_abs.parents or out_abs in src_abs.parents:
		raise SystemExit(f"toss_build: {src}와 {out}은 서로 안에 있으면 안 됨")
	if out.exists():
		# 지난번에 만든 묶음만 지운다 (다른 폴더를 잘못 주어도 지우지 않게)
		old = out / "index.html"
		if not (old.is_file() and MARK in old.read_text(encoding="utf-8")):
			raise SystemExit(f"toss_build: {out}이 이미 있고 토스 묶음이 아님")
		shutil.rmtree(out)
	out.mkdir(parents=True)
	for path in sorted(src.iterdir()):
		if path.is_file() and path.name not in SKIP_FILES:
			shutil.copy2(path, out / path.name)
		elif path.is_dir() and path.name not in SKIP_DIRS:
			shutil.copytree(path, out / path.name)
	html = out / "index.html"
	html.write_text(toss_html(html.read_text(encoding="utf-8")), encoding="utf-8")
	shutil.copy2(bridge, out / "toss_bridge.js")
	bad = forbidden_code(out)
	if bad:
		raise SystemExit("toss_build: 앱인토스 검수에 걸리는 코드(eval·new Function)가 있음: " + ", ".join(bad))
	return sorted(str(p.relative_to(out)) for p in out.rglob("*") if p.is_file())


def main(argv):
	if len(argv) not in (2, 3):
		print(__doc__, file=sys.stderr)
		return 2
	files = build(Path(argv[0]), Path(argv[1]), Path(argv[2]) if len(argv) == 3 else BRIDGE)
	print(f"토스 묶음 {argv[1]}: 파일 {len(files)}개")
	return 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))

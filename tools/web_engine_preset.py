"""웹 내보내기 설정(export_presets.cfg)이 전용 웹 엔진을 쓰게 바꾼다 (CI에서만 실행).

저장소의 설정은 비워 두어 내 컴퓨터에서는 공식 엔진으로 내보내고,
CI가 사이트를 빌드하기 직전에만 이 스크립트로 전용 엔진 경로를 넣는다.
사용: python3 tools/web_engine_preset.py 엔진.zip [export_presets.cfg]
"""
import pathlib
import re
import sys


def use_template(cfg_text: str, template: str) -> str:
	"""Web 설정의 custom_template/release 값을 template 경로로 바꾼 글을 돌려준다."""
	pattern = re.compile(r'^custom_template/release=".*"$', re.MULTILINE)
	if len(pattern.findall(cfg_text)) != 1:
		raise ValueError("custom_template/release 줄이 정확히 하나여야 합니다")
	escaped = template.replace("\\", "\\\\").replace('"', '\\"')
	return pattern.sub(lambda _m: f'custom_template/release="{escaped}"', cfg_text)


def main(argv: list[str]) -> int:
	if len(argv) not in (2, 3):
		print(__doc__, file=sys.stderr)
		return 2
	template = pathlib.Path(argv[1]).expanduser().resolve()
	if not template.is_file():
		print(f"전용 웹 엔진이 없습니다: {template}", file=sys.stderr)
		return 1
	cfg = pathlib.Path(argv[2] if len(argv) == 3 else "export_presets.cfg")
	cfg.write_text(use_template(cfg.read_text(encoding="utf-8"), str(template)), encoding="utf-8")
	print(f"웹 내보내기가 전용 엔진을 씀: {template}")
	return 0


if __name__ == "__main__":
	sys.exit(main(sys.argv))

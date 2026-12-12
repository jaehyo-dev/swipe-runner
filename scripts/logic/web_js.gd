class_name WebJs
extends RefCounted
## 웹 셸의 함수 모음(web/shell.html window.swipeWeb)을 부르는 통로 (v0.13.0).
## 예전에는 JS 글을 만들어 JavaScriptBridge.eval로 돌렸다. 앱인토스 검수(밖에서 받은 코드 실행 금지, 예: eval)에 걸리지 않게
## 이제 셸에 정해 둔 함수만 부르고, 전용 웹 엔진도 eval을 빼고 빌드한다 (tools/web_engine/no_eval.py).
## 웹이 아니면(데스크톱·테스트) 모든 함수가 빈 값을 돌려주거나 아무 일도 하지 않는다.

static var _api: JavaScriptObject = null


## window.swipeWeb (웹이 아니면 null)
static func api() -> JavaScriptObject:
	if _api == null and OS.has_feature("web"):
		_api = JavaScriptBridge.get_interface("swipeWeb")
	return _api


## 주소의 ?이름=값 (없으면 "")
static func query(key: String) -> String:
	var js := api()
	return str(js.query(key)) if js else ""


## 누르는 화면(휴대폰)인가
static func phone() -> bool:
	var js := api()
	return bool(js.phone()) if js else false


## 기기 배율 (웹이 아니면 1)
static func dpr() -> float:
	var js := api()
	return float(js.dpr()) if js else 1.0


## 나중에 받는 음악 폴더 주소
static func music_base() -> String:
	var js := api()
	return str(js.musicBase()) if js else ""


## window[이름] = 값 (측정·셸 연결용. 값은 참거짓·숫자·문자열)
static func set_value(name: String, value: Variant) -> void:
	var js := api()
	if js:
		js.setValue(name, value)  # set은 Godot Object.set과 겹쳐 이름을 달리한다


## window[이름] = 지금 시각(performance.now)
static func mark(name: String) -> void:
	var js := api()
	if js:
		js.mark(name)

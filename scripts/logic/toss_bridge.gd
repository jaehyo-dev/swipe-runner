class_name TossBridge
extends RefCounted
## 앱인토스(토스 앱 안)에서만 쓰는 토스 기능 연결 (v0.13.0, 자동 테스트 대상).
## JS 쪽은 web/toss/src/bridge_core.js의 window.swipeToss. 토스 앱 밖(사이트·데스크톱)에서는 없으므로 모든 함수가 아무 일도 하지 않는다.
## - 저장소: user:// 저장 파일들을 토스 저장소(기기 안, 토스 사용자 키마다 자리가 따로)에 JSON 한 덩어리로 맞춰 둔다.
##   웹뷰 데이터(user://)가 지워져도 기록이 남게 하는 예비. 이 기기의 파일이 늘 먼저이고, 없는 파일만 되살린다
##   (토스 저장소 쓰기가 한 번 빠졌을 때 옛 기록이 새 기록을 덮지 않게). 기기 사이 동기화는 SDK 문서에 없다.
## - 리더보드: 판이 끝날 때 일반 모드 최고 점수를 낸다 (진입 직후에는 내지 않는다: 게임 프로필이 아직 없을 수 있음).
## - 안전 영역: 홈 화면 앱(window.pwa.insets)과 같은 모양의 문자열을 돌려준다.
## - 행동 기록: 판 시작·끝. 진동: 토스 햅틱.

## 토스 저장소에 맞춰 두는 user:// 파일 (각 기록 클래스의 경로에서 이름만)
static var SAVE_FILES: PackedStringArray = [
	SaveData.PATH.get_file(),
	SkinBook.PATH.get_file(),
	BestRecord.PATH.get_file(),
	DailyRecord.DAILY_PATH.get_file(),
]

## 토스 기능이 있는가 (토스 앱 웹뷰 안)
var available := false
## 마지막으로 토스 저장소와 맞춘 내용 {파일 이름: 내용}. 같으면 다시 보내지 않는다
var synced := {}
## 이번 실행에서 리더보드에 낸 가장 높은 점수 (같은 점수를 판마다 다시 내지 않는다)
var submitted := 0
var _js: Variant = null


func _init(js: Variant = null) -> void:
	_js = js
	available = js != null


## 웹이면 window.swipeToss를 찾는다 (토스 앱용 빌드에만 있음)
static func detect() -> TossBridge:
	if OS.has_feature("web"):
		var js: Variant = JavaScriptBridge.get_interface("swipeToss")
		if js != null:
			return TossBridge.new(js)
	return TossBridge.new()


## 앱 시작 때 한 번, 기록을 읽기 전에: 이 기기에 없는 저장 파일만 토스 저장소에서 되살린다. 되살린 파일 수
## (있는 파일은 그대로 두고, 다르면 다음 push_saves가 이 기기의 것을 토스 저장소로 보낸다)
func restore_saves(dir := "user://") -> int:
	if not available:
		return 0
	var files := TossBridge.parse_snapshot(str(_js.snapshot()))
	synced = files.duplicate()  # 토스 저장소에 지금 있는 내용
	var count := 0
	for name: String in files:
		var path := dir.path_join(name)
		if FileAccess.file_exists(path):
			continue
		if BestRecord.write_atomic(path, files[name]):
			count += 1
		else:
			push_warning("TOSS %s에 쓰지 못함" % name)
	return count


## 바뀐 저장 파일이 있으면 묶어서 토스 저장소에 보낸다. 보냈으면 true
## (판이 끝날 때, 일시정지할 때, 메인 화면에서 2초마다 부른다. 같으면 아무 일도 안 함)
func push_saves(dir := "user://") -> bool:
	if not available:
		return false
	if bool(_js.lost()):  # 지난번에 보낸 것이 실제로는 저장되지 않았다: 다시 보낸다
		synced = {}
	var now := TossBridge.read_saves(dir)
	if now.is_empty() or now == synced:
		return false
	if not bool(_js.save(JSON.stringify(now))):  # JS가 거절: 시작 때 저장소를 못 읽었으면 덮어쓰지 않는다
		return false
	synced = now
	return true


## 안전 영역 문자열 (PwaState.insets가 읽는 모양). 토스 밖이면 ""
func insets() -> String:
	return str(_js.insets()) if available else ""


## 판이 끝난 뒤: 일반 모드 최고 점수를 리더보드에. 이번 실행에서 낸 점수보다 높을 때만 (0점은 내지 않는다)
func submit_best(best: int) -> bool:
	if not available or best <= submitted:
		return false
	_js.submitScore(str(best))
	submitted = best
	return true


## 행동 기록 (이름, 값은 문자열·숫자·참거짓만)
func log_event(event_name: String, params := {}) -> void:
	if available:
		_js.log(event_name, JSON.stringify(params))


## 토스 햅틱 (tickWeak, success, error ...)
func haptic(type: String) -> void:
	if available:
		_js.haptic(type)


## 저장 파일 묶음 JSON → {파일 이름: 내용}. 모르는 파일·문자열이 아닌 값·깨진 JSON은 버린다
static func parse_snapshot(text: String) -> Dictionary:
	if text.is_empty():
		return {}
	var json := JSON.new()  # JSON.parse_string은 깨진 글에 엔진 오류를 찍는다: 조용히 버린다
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var data: Dictionary = json.data
	var files := {}
	for name: Variant in data:
		if name is String and name in SAVE_FILES and data[name] is String:
			files[name] = data[name]
	return files


## 지금 user://에 있는 저장 파일들 {파일 이름: 내용} (없는 파일은 빠짐)
static func read_saves(dir := "user://") -> Dictionary:
	var files := {}
	for name in SAVE_FILES:
		var path := dir.path_join(name)
		if FileAccess.file_exists(path):
			files[name] = FileAccess.get_file_as_string(path)
	return files

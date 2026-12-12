extends TestCase
## 토스 기능 연결(v0.13.0): 저장소 되살리기·맞추기, 리더보드, 안전 영역, 행동 기록, 진동.
## 진짜 window.swipeToss 대신 같은 함수를 가진 가짜 JS 객체로 확인한다 (토스 앱 밖에서는 아무 일도 하지 않아야 한다).

const DIR := "user://test_toss_bridge"


## web/toss/src/bridge_core.js의 swipeToss와 같은 함수들
class FakeJs:
	extends RefCounted
	var stored := ""
	var accept := true
	var saves: Array[String] = []
	var scores: Array[String] = []
	var logs: Array = []
	var haptics: Array[String] = []
	var inset_text := "47,0,34,0,390,844"
	var lost_once := false

	func snapshot() -> String:
		return stored

	func save(json: String) -> bool:
		if accept:
			saves.append(json)
		return accept

	func lost() -> bool:
		var was := lost_once
		lost_once = false
		return was

	func insets() -> String:
		return inset_text

	func submitScore(score: String) -> void:
		scores.append(score)

	func log(event_name: String, params: String) -> void:
		logs.append([event_name, params])

	func haptic(type: String) -> void:
		haptics.append(type)


func _clean() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(name))


func _write(name: String, text: String) -> void:
	var f := FileAccess.open(DIR.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_저장_파일_이름은_기록_클래스의_경로와_같음() -> void:
	assert_eq(TossBridge.SAVE_FILES.size(), 4)
	assert_true(BestRecord.PATH.get_file() in TossBridge.SAVE_FILES)
	assert_true(DailyRecord.DAILY_PATH.get_file() in TossBridge.SAVE_FILES)
	assert_true(SaveData.PATH.get_file() in TossBridge.SAVE_FILES)
	assert_true(SkinBook.PATH.get_file() in TossBridge.SAVE_FILES)


func test_모르는_파일과_문자열이_아닌_값과_깨진_JSON은_버림() -> void:
	var best := BestRecord.PATH.get_file()
	var text := JSON.stringify({best: "120", "../evil.txt": "x", SaveData.PATH.get_file(): 3})
	assert_eq(TossBridge.parse_snapshot(text), {best: "120"})
	assert_eq(TossBridge.parse_snapshot(""), {})
	assert_eq(TossBridge.parse_snapshot("{깨짐"), {})
	assert_eq(TossBridge.parse_snapshot("[1, 2]"), {})


func test_이_기기에_없는_파일만_토스_저장소에서_되살림() -> void:
	_clean()
	var best := BestRecord.PATH.get_file()
	var skins := SkinBook.PATH.get_file()
	var js := FakeJs.new()
	js.stored = JSON.stringify({best: "120", skins: "[skins]\nselected=\"mint\"\n"})
	var toss := TossBridge.new(js)
	assert_eq(toss.restore_saves(DIR), 2, "웹뷰 데이터가 지워진 기기: 모두 되살린다")
	assert_eq(FileAccess.get_file_as_string(DIR.path_join(best)), "120")
	assert_eq(BestRecord.new(DIR.path_join(best)).best, 120, "되살린 파일을 기록 클래스가 그대로 읽는다")
	assert_false(toss.push_saves(DIR), "되살린 그대로면 다시 보내지 않는다")
	assert_eq(js.saves.size(), 0)
	_clean()


func test_이_기기의_기록이_먼저이고_다르면_토스_저장소로_보냄() -> void:
	_clean()
	var best := BestRecord.PATH.get_file()
	_write(best, "150")  # 지난 실행에서 토스 저장소 쓰기가 빠졌다: 저장소에는 옛 기록
	var js := FakeJs.new()
	js.stored = JSON.stringify({best: "120"})
	var toss := TossBridge.new(js)
	assert_eq(toss.restore_saves(DIR), 0)
	assert_eq(FileAccess.get_file_as_string(DIR.path_join(best)), "150", "옛 기록이 새 기록을 덮지 않는다")
	assert_true(toss.push_saves(DIR))
	assert_eq(JSON.parse_string(js.saves[0]), {best: "150"})
	_clean()


func test_실제_저장이_실패했으면_다시_보냄() -> void:
	_clean()
	var js := FakeJs.new()
	var toss := TossBridge.new(js)
	toss.restore_saves(DIR)
	_write(BestRecord.PATH.get_file(), "12")
	assert_true(toss.push_saves(DIR))
	assert_false(toss.push_saves(DIR))
	js.lost_once = true  # JS: 받아들였던 저장이 나중에 실패
	assert_true(toss.push_saves(DIR))
	assert_eq(js.saves.size(), 2)
	_clean()


func test_바뀐_것이_있을_때만_묶어서_보냄() -> void:
	_clean()
	var best := BestRecord.PATH.get_file()
	var toss := TossBridge.new(FakeJs.new())
	toss.restore_saves(DIR)  # 새 사용자: 저장소가 비어 있다
	assert_false(toss.push_saves(DIR), "파일이 하나도 없으면 보내지 않는다")
	_write(best, "33")
	assert_true(toss.push_saves(DIR))
	assert_false(toss.push_saves(DIR), "같은 내용은 한 번만")
	var sent: Dictionary = JSON.parse_string(toss._js.saves[0])
	assert_eq(sent, {best: "33"})
	_write(best, "40")
	assert_true(toss.push_saves(DIR))
	assert_eq(toss._js.saves.size(), 2)
	_clean()


func test_JS가_거절하면_다음에_다시_보냄() -> void:
	_clean()
	var js := FakeJs.new()
	js.accept = false  # 시작 때 저장소를 못 읽었다: 덮어쓰지 않는다
	var toss := TossBridge.new(js)
	toss.restore_saves(DIR)
	_write(BestRecord.PATH.get_file(), "7")
	assert_false(toss.push_saves(DIR))
	assert_eq(toss.synced, {}, "보내지 못한 내용은 맞춘 것으로 치지 않는다")
	js.accept = true
	assert_true(toss.push_saves(DIR))
	_clean()


func test_리더보드는_0점을_내지_않고_오른_점수만_한_번씩() -> void:
	var js := FakeJs.new()
	var toss := TossBridge.new(js)
	assert_false(toss.submit_best(0))
	assert_true(toss.submit_best(152))
	assert_false(toss.submit_best(152), "BEST가 그대로면 판마다 다시 내지 않는다")
	assert_true(toss.submit_best(160))
	assert_eq(js.scores, ["152", "160"])


func test_안전_영역_행동_기록_진동을_JS로_넘김() -> void:
	var js := FakeJs.new()
	var toss := TossBridge.new(js)
	assert_eq(PwaState.insets(toss.insets(), Vector2(390, 844)), Vector2(47, 34))
	toss.log_event("game_over", {"score": 10, "mode": "normal"})
	assert_eq(js.logs[0][0], "game_over")
	assert_eq(JSON.parse_string(js.logs[0][1]), {"score": 10.0, "mode": "normal"})
	toss.haptic("success")
	assert_eq(js.haptics, ["success"])


func test_토스_앱_안이면_진동을_토스_햅틱으로() -> void:
	var js := FakeJs.new()
	var h := Haptics.detect(TossBridge.new(js))
	assert_true(h.supported, "아이폰도 토스 앱 안에서는 진동한다")
	h.fire(Haptics.Event.CRASH)
	h.fire(Haptics.Event.PERFECT)
	h.fire(Haptics.Event.NEW_BEST)
	assert_eq(js.haptics, ["error", "tickWeak", "success"])
	h.enabled = false
	h.fire(Haptics.Event.CRASH)
	assert_eq(js.haptics.size(), 3, "설정에서 끄면 토스 햅틱도 끈다")


func test_토스_앱_밖에서는_아무_일도_하지_않음() -> void:
	_clean()
	_write(BestRecord.PATH.get_file(), "9")
	var toss := TossBridge.detect()  # 데스크톱(테스트): window.swipeToss 없음
	assert_false(toss.available)
	assert_eq(toss.restore_saves(DIR), 0)
	assert_false(toss.push_saves(DIR))
	assert_eq(toss.insets(), "")
	assert_false(toss.submit_best(100))
	toss.log_event("game_start")
	toss.haptic("tap")
	assert_false(Haptics.detect(toss).supported)
	_clean()

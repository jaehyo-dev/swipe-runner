extends TestCase
## 웹 셸 함수 모음 통로(WebJs, v0.13.0): 웹이 아니면 빈 값, 셸 함수 이름이 Godot JavaScriptObject 함수와 겹치지 않음.
## (js.set(...)처럼 Godot Object 함수와 같은 이름을 부르면 JS 함수에 닿지 않는다)

const SHELL := "res://web/shell.html"


func test_웹이_아니면_빈_값() -> void:
	assert_false(OS.has_feature("web"))
	assert_eq(WebJs.api(), null)
	assert_eq(WebJs.query("seed"), "")
	assert_false(WebJs.phone())
	assert_eq(WebJs.dpr(), 1.0)
	assert_eq(WebJs.music_base(), "")
	WebJs.set_value("lowRate", true)  # 아무 일도 하지 않고 오류도 없다
	WebJs.mark("gameReady")


## 셸(window.swipeWeb)과 토스 연결 파일(window.swipeToss)의 함수 이름
func _shell_names() -> PackedStringArray:
	var text := FileAccess.get_file_as_string(SHELL)
	var start := text.find("window.swipeWeb = (function () {")
	assert_true(start >= 0, "셸에 window.swipeWeb이 없음")
	var block := text.substr(start, text.find("\n}());", start) - start)
	var names := PackedStringArray()
	for line in block.split("\n"):
		# 두 칸 탭 들여쓰기의 "이름(" 줄이 함수
		if line.begins_with("\t\t") and not line.begins_with("\t\t\t") and line.contains("(") and not line.strip_edges().begins_with("//"):
			var name := line.strip_edges().get_slice("(", 0)
			if name.is_valid_identifier():
				names.append(name)
	return names


func test_셸_함수_이름이_JavaScriptObject_함수와_겹치지_않음() -> void:
	var names := _shell_names()
	assert_true(names.size() > 15, "셸 함수 이름을 못 읽음: %s" % [names])
	# 토스 연결 파일(web/toss/src/bridge_core.js)이 게임에 내주는 이름
	names.append_array(["ready", "snapshot", "save", "lost", "insets", "submitScore", "log", "haptic", "isPrepared", "hasUserKey"])
	var godot := {}
	for m in ClassDB.class_get_method_list("JavaScriptObject"):
		godot[m["name"]] = true
	assert_true(godot.has("set") and godot.has("call"), "JavaScriptObject 함수 목록을 못 받음")
	var clash := PackedStringArray()
	for name in names:
		if godot.has(name):
			clash.append(name)
	assert_eq(clash, PackedStringArray())

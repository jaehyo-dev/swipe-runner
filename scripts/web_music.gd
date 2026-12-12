class_name WebMusic
extends RefCounted
## 웹의 음악 재생. 엔진 샘플 재생은 곡을 표본 단위로 이어 줄 수 없고(반복 틈 5~27ms, 재생 위치 1초 지연) 곡을 한 번에 디코딩해 프레임이 막힌다.
## 그래서 Web Audio 노드를 직접 다룬다: 곡을 프레임마다 조금씩 디코딩해 AudioBuffer에 채우고, 경계 시각에 start(when)/stop(when)으로 잇는다.
## 브라우저 decodeAudioData는 쓰지 않는다: 오래된 Safari는 Vorbis를 못 푼다.
## 엔진의 AudioContext는 export_presets.cfg의 html/head_include가 window.gameAudioCtx로 남겨 둔다.
## v0.11.2 head_include: 휴대폰은 출력 버퍼를 20ms(latencyHint 0.02)로 조금 늘린다(오디오 스레드가 잠깐 밀려도 버틴다. 늘어난 지연은 position()이 빼고,
## 보고하지 않는 브라우저여도 20ms 안). 엔진이 효과음마다 붙이는 위치 워클릿(128표본마다 메시지)은 게임이 쓰지 않아 빈 노드로 바꾼다.
## 메모리(아이폰 대비): 곡마다 실제로 쓸 4마디 구간만 푼다. 들고 있는 것은 재시작용 첫 곡과 다음 곡뿐이고, 지금 곡은 재생 노드가 붙들고 있다가 끝나면 사라진다.

const CHUNK_FRAMES := 2048
## 한 프레임에 디코딩에 쓰는 시간 (마이크로초). 느린 기기는 더 오래 걸릴 뿐 프레임이 막히지 않는다.
const SLICE_USEC := 3000
const CHUNKS_MAX := 5000
const TAIL := 0.02  # 구간 뒤에 더 푸는 시간(초): 경계에서 다음 곡과 겹치는 동안 앞 곡이 이어진다


var _js: JavaScriptObject
var _first: int          # 재시작 때 바로 틀어야 하는 곡: 버리지 않는다
var _have := {}          # 단계 -> 풀어 둔 구간의 곡 안 시작 위치(초)
var _job_step := -1      # 지금 푸는 곡
var _job_from := 0.0
var _playback: AudioStreamPlayback
var _left := 0


func _init(start_step: int) -> void:
	WebJs.api().makeMusic()  # Web Audio 재생기 window.gameMusic (JS는 web/shell.html swipeWeb.makeMusic, v0.12.3까지는 이 파일에 있었다)
	_js = JavaScriptBridge.get_interface("gameMusic")
	_first = start_step
	want(start_step, 0.0)
	# 첫 곡은 첫 입력에 바로 나와야 하므로 가림막 뒤(로딩 중)에 끝낸다. 아직 받지 못한 곡(개발용 ?bpm)은 받은 뒤 프레임마다 푼다
	for i in (CHUNKS_MAX if _playback else 0):  # 횟수 제한: 안에서 오류가 나도 페이지가 멈추지 않게
		if is_ready(start_step, 0.0):
			break
		decode_slice()


## 맨 위 단계는 경계 없이 곡 전체를 돌므로 처음부터 한 바퀴를 푼다
static func _is_top(step: int) -> bool:
	return step == MusicLadder.STEPS.size() - 1


static func _key(step: int, from: float) -> float:
	return 0.0 if _is_top(step) else from


func is_ready(step: int, from: float) -> bool:
	return _have.has(step) and is_equal_approx(_have[step], _key(step, from))


## 이 곡의 from초 위치 구간을 풀어 둔다. 첫 곡이 아닌 다른 곡은 버린다.
func want(step: int, from: float) -> void:
	if not AudioManager.has_track(step):  # 아직 받는 중: 받으면 다음 프레임에 다시 불린다
		return
	if is_ready(step, from) or (_job_step == step and is_equal_approx(_job_from, _key(step, from))):
		return
	for held: int in _have.keys():
		if held != _first:
			_js.drop(held)
			_have.erase(held)
	if _job_step >= 0 and _job_step != _first:  # 풀다 만 곡도 들고 있지 않는다
		_js.drop(_job_step)
	var rate := AudioServer.get_mix_rate()
	var span := MusicLadder.lap_time(step) if _is_top(step) else MusicLadder.span_time(step)
	_left = roundi(span * rate) + (0 if _is_top(step) else roundi(TAIL * rate))
	_js.alloc(step, _left, rate, 0.0 if _is_top(step) else span)
	_job_step = step
	_job_from = _key(step, from)
	_playback = AudioManager.open_track(AudioManager.tracks[step], _job_from)


## 프레임마다 부른다. 지금 곡을 budget 마이크로초만큼 디코딩한다.
func decode_slice(budget := SLICE_USEC) -> void:
	_js.tick()
	var from := Time.get_ticks_usec()
	while _playback != null and Time.get_ticks_usec() - from < budget:
		var n := mini(CHUNK_FRAMES, _left)
		_js.feed(_job_step, Marshalls.raw_to_base64(_playback.mix_audio(1.0, n).to_byte_array()))
		_left -= n
		if _left == 0:
			_have[_job_step] = _job_from
			_job_step = -1
			_playback = null


func play(step: int, fade: float) -> void:
	_js.play(step, fade)


## from: 곡 안 위치(초). 버퍼는 구간 시작부터 들어 있으므로 그만큼 뺀다.
func schedule(step: int, at: float, from: float) -> void:
	_js.schedule(step, at, AudioManager.SWITCH_BLEND, from - _have[step])


func position() -> float:
	return float(_js.position())


## at: 멈출 판 시간(초, position 기준). 화면이 멈춘 음악 시간
func hold(on: bool, at: float) -> void:
	_js.hold(on, at)


## 이어 하기: 들리는 시계로 delay초 뒤 멈춘 자리부터 다시 들리게 예약한다. 숫자 세기 시작 시각(now 기준)
func resume_in(delay: float) -> float:
	return float(_js.resumeIn(delay))


## 지금 귀에 들리는 오디오 시계(초)
func now() -> float:
	return float(_js.now())


func running() -> bool:
	return bool(_js.running())


## 지난 호출 뒤 출력 시계 최댓값(ms) 또는 null (AudioGapMeter.push)
func peak() -> Variant:
	return _js.peak()


## [출력 표본율 Hz, 출력 지연 초]
func info() -> PackedFloat64Array:
	var parts := str(_js.info()).split(",")
	return PackedFloat64Array([parts[0].to_float(), parts[1].to_float()])


func set_db(db: float) -> void:
	_js.setDb(db)

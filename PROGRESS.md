# 진행 기록

지난 기록(v0.1.0 ~ v0.11.3)은 [docs/PROGRESS_ARCHIVE.md](docs/PROGRESS_ARCHIVE.md).

## v0.12.1 휴대폰 화질, 저전력 모드 30fps, PWA 범위
- AUTO 3D 배율 2.0 → 2.5 → 3.0: 3초 동안 99% 일하는 시간(rAF 시작 ~ 그리기 뒤 메시지) ≤ 갱신 간격 70%면 올림. 밀리면 배율부터 내리고 그 배율은 다시 안 올림. HIGH = 3.0 + MSAA 4x
- 가는 선: 난간·테두리·기호는 fwidth로 가장자리 녹이기, 대시·방울 이음선은 1.5픽셀 최소 폭 + 옅게. 엔진(Compatibility)은 alpha-to-coverage가 없어 알파 대신 색 섞기
- 30Hz: 예전 판단기가 33ms를 모두 느림으로 봐 끝까지(4단계) 낮췄음 → 갱신 간격 기준 판단 + 30Hz면 한 단계만. 엔진이 이미 프레임 시간을 33.33ms로 고르게 줘서 보간 코드는 안 넣음
- 휴대폰 ?bpm 로딩 멈춤 버그 수정. 측정 도구 tools/web_probe.mjs(?probe=1), 기록 review/v0.12.1/
- versions/ 서비스 워커 제외는 이미 됨 → 자동 테스트로 고정

## v0.12.2 발열 줄이기, 저전력 모드 품질 오판, 기둥 뒷면 테두리
- 30Hz: 가끔 46ms로 Q4까지 내려가던 것 → 30Hz면 한 단계만, 그 뒤는 열 신호만. 열 신호 = 1분 (일한 시간 ÷ 삼각형 수)가 처음의 120% 이상이면 한 단계(다시 안 올림), 갱신 간격·단계·배율·3D 화소가 바뀌면 기준 새로
- AUTO 배율 2.5까지(3.0은 HIGH). 메인·일시정지·설정·게임 오버 30fps(셸 rAF 감싸기 window.lowRate, 측정은 rawRAF). 음악 디코딩 예산은 프레임 간격 비례
- 기둥 테두리 전용 셰이더 pillar_edge(block.gdshaderinc + CUT_BEHIND): 카메라 광선이 몸통을 지나 온 뒷면 테두리는 discard
- 저전력 안내 LOW POWER MODE: 30 FPS, 셸 폴링 0.5 → 2초. 포도 스킨은 그대로(구분됨)
- 측정: 30j에서 v0.12.1 Q2까지(계속 내려감) / v0.12.2 Q1 유지, 160BPM 넘는 250초 열 오판 0회, 메인 화면 초당 3D 화소 -78%. 헤드리스 CPU 값은 흔들려 판단에 안 씀. 기록 docs/REVIEW_v0.12.2.md
- 리뷰: architect(디코딩·discard 분리 수용, 열은 기록만 → 거절), Codex 6개 수용, ponytail 1개 수용. 전체 테스트 395 통과

## v0.12.3 전용 웹 엔진 (2026-12-12 main에 올려 배포, 사용자 휴대폰에서 확인)
- 목적: 앱인토스 첫 화면 10초 규칙. 공식 웹 엔진 wasm 압축 10,084,297 → 전용 5,225,498바이트(js 68,400 → 61,573, pck 그대로, 합계 11.2 → 6.3MB)
- tools/web_engine/: build_template.sh(물리·길찾기·XR·고급 GUI·안 쓰는 모듈 끔, lto=full, optimize=size) + swipe_pulse.build(안 쓰는 클래스 81개)
- CI: .github/actions/web-engine이 Godot 4.7.2 + emsdk 4.0.11로 빌드하고 캐시(첫 빌드 로컬 4코어 8분). tools/web_engine_preset.py가 CI에서만 내보내기 설정에 넣음. versions/ 옛 버전은 공식 엔진
- 확인: 같은 설정의 리눅스 실행 파일(CHECK_LINUX=1, 테스트용 RegEx만 켬)로 테스트 395 통과, 메인 화면 1800프레임·사람 모델 60초 플레이 오류 없음
- 리뷰: svg(탭 아이콘 icon.svg)·brotli(엔진 기본 글꼴 woff2, 성능 표시 글자)는 다시 켬(+0.2MB). 캐시는 꺼내기·저장 분리. 글자 서버가 fb라 Poppins 커닝이 공식 빌드와 조금 다를 수 있음
- 못 한 것: 브라우저 실제 로딩(클라우드에서 브라우저를 못 받음) → 맥에서 web_probe.mjs나 휴대폰으로 확인 필요

## v0.13.0 앱인토스 필수 기능 5개 (작업 브랜치 wip/toss-sdk, main에는 아직 안 올림)
- web/toss: @apps-in-toss/web-framework 3.13.0을 esbuild로 묶은 window.swipeToss (eval 없음, 21KB gzip). 사용자 키(User.getAnonymousKey, 실패 시 anon)·Storage·Game.setLeaderboardScore·SafeArea·Analytics.log·Device.triggerHaptic
- 저장: user:// 저장 파일 4개를 JSON 한 덩어리로 Storage 'saves:<사용자 키>'(기기 안 저장소)에. 시작 때 없는 파일만 되살림(이 기기 우선), 게임 오버·EQUIP·앱이 뒤로 갈 때·메인 화면 2초마다 바뀐 것만 보냄. 키나 저장소를 못 읽은 실행은 읽지도 쓰지도 않고, 쓰기 실패는 다시 보냄
- 게임 쪽 scripts/logic/toss_bridge.gd(TossBridge): JavaScriptBridge.get_interface로만 부름. 토스 밖에서는 모두 아무 일도 안 함. 진동은 Haptics.detect(toss)가 토스 햅틱으로
- 리더보드: 판이 끝난 뒤 일반 모드 BEST가 오를 때만(리더보드는 하나, 진입 직후 제출 금지 규칙). 옛 토스 앱(isSupported false)은 건너뜀, SDK 예외는 JS 안에서 끝냄
- 테스트: JS 11개(node --test), Godot test_toss_bridge.gd(가짜 JS 객체). CI에서 Node 24로 npm ci·test·build
- eval 걷어내기: 게임 27곳을 셸 window.swipeWeb 함수 호출(scripts/logic/web_js.gd)로, 웹 음악 JS도 셸로. 엔진은 no_eval.py로 godot_js_eval 몸체를 빼고 빌드(엔진 캐시 다시 빌드)
- 토스 묶음: tools/toss_build.py → web/toss/bundle → npx ait build → swipe-pulse.ait (CI 산출물 toss-ait). 묶음 안 html·js에 eval·new Function이 있으면 실패. 토스 안 공유는 주소 없이 글만
- 못 한 것: 실제 토스 앱 실행(콘솔 등록·샌드박스 앱 필요), 리더보드는 미니앱 검수 승인 뒤에만 동작, 브라우저 실행 확인(여기서는 브라우저 없음). appName 임시 swipe-pulse

## 나중에(앱 출시 때)
- 휴대폰 음악 지지직: 앱(네이티브 오디오)에서 다시 확인. 48kHz 변환·출력 버퍼 조정은 그때

## 이어서 할 일
- 맥에서 v0.12.2까지 (작업 브랜치 wip/v0.12.2, main에 올림)
- 아이폰에서 직접: 저전력 모드 켬 → 성능 표시 Q1 유지·메인 화면 LOW POWER 안내, 끔 → 10분 플레이 뒤 발열을 v0.12.1과 비교, 기둥 뒷면 테두리, UPDATE로 받기
- 열 신호 HEAT 콘솔 줄로 실기기 곡선 확인(필요하면 20% 기준 조정). 다음 단계는 사용자와 정함

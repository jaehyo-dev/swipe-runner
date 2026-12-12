// 토스 기능 묶음(sdk)을 받아 게임이 부를 window.swipeToss 모양을 만든다.
// sdk를 바깥에서 받는 이유: 자동 테스트에서 가짜 sdk로 바꿔 끼우려고 (test/bridge.test.mjs).
// 게임(Godot)은 JavaScriptBridge로 문자열·참거짓만 주고받으므로 모든 값은 그렇게 돌려준다.
// 어떤 함수도 예외를 게임 쪽으로 올리지 않는다: 오래된 토스 앱에서는 SDK가 바로 예외를 던지는데,
// 그게 Godot까지 올라가면 그 함수(예: 게임 오버 처리)가 중간에 끊긴다.

// 셸이 엔진을 켜기 전에 사용자 키와 저장 기록을 기다리는 최대 시간 (첫 화면 10초 규칙)
export const PREPARE_LIMIT_MS = 1500;

export function createBridge(sdk, win) {
	let userKey = '';
	let snapshotText = '';
	let readOk = false;     // 사용자 키와 저장소 읽기가 모두 성공했나 (아니면 이번 실행은 읽지도 쓰지도 않는다)
	let prepared = false;   // 사용자 키·저장 기록 받기가 끝났나
	let writable = false;   // 게임이 기록을 읽은 순간 준비가 끝나 있었나 (늦게 온 기록을 덮지 않게)
	let read = false;
	let lost = false;       // 저장소에 쓰기가 실패했다: 게임이 다음에 다시 보낸다

	const storageKey = () => 'saves:' + (userKey || 'anon');
	const warn = (what, error) => win.console && win.console.warn('[swipeToss] ' + what, error);
	// 바로 던지는 예외와 Promise 실패를 모두 여기서 끝낸다
	const quietly = (what, run) => {
		try {
			const result = run();
			if (result && typeof result.catch === 'function') result.catch((error) => warn(what, error));
		} catch (error) {
			warn(what, error);
		}
	};
	const supported = (fn) => {
		try {
			return typeof fn === 'function' && (typeof fn.isSupported !== 'function' || fn.isSupported());
		} catch (error) {
			return false;
		}
	};

	async function prepare() {
		try {
			// 토스 사용자마다 기록 자리를 따로 둔다. 사용자 키를 아예 지원하지 않는 옛 토스 앱만 'anon' 자리.
			// 지원하는데 이번에만 못 받았으면 다른 자리를 읽고 쓰지 않게 이번 실행은 저장소를 쓰지 않는다.
			if (supported(sdk.User.getAnonymousKey)) {
				const key = await sdk.User.getAnonymousKey();
				if (!key || key.type !== 'HASH' || typeof key.hash !== 'string' || key.hash === '') throw new Error('사용자 키 모양이 다름');
				userKey = key.hash;
			}
			snapshotText = (await sdk.Storage.getItem(storageKey())) || '';
			readOk = true;
		} catch (error) {
			warn('사용자 키나 저장 기록을 못 받음', error);
		}
		prepared = true;
	}

	const preparing = prepare();
	const ready = Promise.race([preparing, new Promise((resolve) => win.setTimeout(resolve, PREPARE_LIMIT_MS))]);

	return {
		// 셸(web/shell.html)이 엔진을 켜기 전에 기다린다
		ready,
		isPrepared: () => prepared,
		hasUserKey: () => userKey !== '',
		// 게임이 앱 시작 때 한 번 부른다: 저장 파일 묶음 JSON {파일 이름: 내용}, 없으면 ''
		snapshot() {
			if (!read) {
				read = true;
				writable = prepared && readOk;
			}
			return writable ? snapshotText : '';
		},
		// 저장 파일 묶음 JSON을 토스 저장소에 쓴다. 받아들였으면 true (실제 쓰기 실패는 lost()로 알린다)
		save(json) {
			if (!writable || typeof json !== 'string') return false;
			try {
				sdk.Storage.setItem(storageKey(), json).catch((error) => {
					lost = true;
					warn('저장 실패', error);
				});
				return true;
			} catch (error) {
				warn('저장 실패', error);
				return false;
			}
		},
		// 지난번에 받아들인 저장이 실패했나 (한 번 알리면 지운다)
		lost() {
			const was = lost;
			lost = false;
			return was;
		},
		// 안전 영역: "위,오른쪽,아래,왼쪽,창 너비,창 높이" (CSS px, 홈 화면 앱 window.pwa.insets()와 같은 모양)
		insets() {
			try {
				const s = sdk.SafeArea.get();
				return [s.top, s.right, s.bottom, s.left, win.innerWidth, win.innerHeight].join(',');
			} catch (error) {
				warn('안전 영역을 못 읽음', error);
				return '';
			}
		},
		// 리더보드에 점수 제출 (점수는 숫자 문자열). 플레이가 끝난 뒤에만 부른다
		submitScore(score) {
			if (!supported(sdk.Game.setLeaderboardScore)) return;
			quietly('리더보드 제출 실패', () => sdk.Game.setLeaderboardScore({ score: String(score) }).then((result) => {
				if (result && result.statusCode !== 'SUCCESS') warn('리더보드 제출 결과 ' + result.statusCode);
			}));
		},
		// 행동 기록: 이름과 값 JSON
		log(name, paramsJson) {
			let params = {};
			try {
				params = JSON.parse(paramsJson || '{}');
			} catch (error) {
				warn('기록 값이 JSON이 아님', error);
			}
			quietly('기록 실패', () => sdk.Analytics.log({ log_name: String(name), log_type: 'event', params }));
		},
		// 진동: tickWeak, success, error 같은 토스 햅틱 이름
		haptic(type) {
			quietly('진동 실패', () => sdk.Device.triggerHaptic({ type: String(type) }));
		},
	};
}

// 토스 앱 웹뷰 안인가. 밖(일반 브라우저)에서는 window.swipeToss를 만들지 않아 게임이 웹 버전처럼 돈다
export function inTossApp(win) {
	return win != null && win.ReactNativeWebView != null;
}

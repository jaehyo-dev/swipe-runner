// bridge_core.js 자동 테스트 (가짜 토스 기능으로). 실행: npm test
import assert from 'node:assert/strict';
import test from 'node:test';
import { PREPARE_LIMIT_MS, createBridge, inTossApp } from '../src/bridge_core.js';

const tick = () => new Promise((resolve) => setImmediate(resolve));

function fakeWindow() {
	return {
		innerWidth: 393,
		innerHeight: 852,
		warnings: [],
		console: { warn(...args) { this.owner.warnings.push(args.join(' ')); } },
		setTimeout: (fn, ms) => setTimeout(fn, ms),
		init() { this.console.owner = this; return this; },
	}.init();
}

function fakeSdk({ key = { type: 'HASH', hash: 'u1' }, stored = {}, failRead = false, slow = false } = {}) {
	const calls = [];
	const store = { ...stored };
	return {
		calls,
		store,
		User: { getAnonymousKey: async () => { if (key instanceof Error) throw key; return key; } },
		Storage: {
			getItem: async (k) => {
				calls.push(['getItem', k]);
				if (slow) await new Promise((resolve) => setTimeout(resolve, PREPARE_LIMIT_MS + 200));
				if (failRead) throw new Error('read');
				return store[k] ?? null;
			},
			setItem: async (k, v) => { calls.push(['setItem', k, v]); store[k] = v; },
		},
		SafeArea: { get: () => ({ top: 47, right: 0, bottom: 34, left: 0 }) },
		Game: { setLeaderboardScore: async (p) => { calls.push(['score', p.score]); return { statusCode: 'SUCCESS' }; } },
		Analytics: { log: async (p) => { calls.push(['log', p]); } },
		Device: { triggerHaptic: async (p) => { calls.push(['haptic', p.type]); } },
	};
}

test('사용자 키별 저장 기록을 읽고, 바뀐 기록을 같은 자리에 쓴다', async () => {
	const sdk = fakeSdk({ stored: { 'saves:u1': '{"best_score_v2.txt":"120"}' } });
	const bridge = createBridge(sdk, fakeWindow());
	await bridge.ready;
	assert.equal(bridge.hasUserKey(), true);
	assert.equal(bridge.snapshot(), '{"best_score_v2.txt":"120"}');
	assert.equal(bridge.save('{"best_score_v2.txt":"130"}'), true);
	await tick();
	assert.equal(sdk.store['saves:u1'], '{"best_score_v2.txt":"130"}');
});

test('사용자 키를 지원하지 않는 옛 토스 앱만 anon 자리에 둔다', async () => {
	const sdk = fakeSdk({ stored: { 'saves:anon': '{"skins.cfg":"a"}' } });
	sdk.User.getAnonymousKey.isSupported = () => false;
	const bridge = createBridge(sdk, fakeWindow());
	await bridge.ready;
	assert.equal(bridge.hasUserKey(), false);
	assert.deepEqual(sdk.calls[0], ['getItem', 'saves:anon']);
	assert.equal(bridge.snapshot(), '{"skins.cfg":"a"}');
	assert.equal(bridge.save('{}'), true);
});

test('지원하는데 사용자 키를 이번에만 못 받으면 읽지도 쓰지도 않는다', async () => {
	const sdk = fakeSdk({ key: new Error('UNKNOWN_ERROR'), stored: { 'saves:anon': '{"skins.cfg":"old"}' } });
	const win = fakeWindow();
	const bridge = createBridge(sdk, win);
	await bridge.ready;
	assert.equal(bridge.snapshot(), '');
	assert.equal(bridge.save('{}'), false);
	assert.equal(sdk.calls.length, 0);
	assert.equal(win.warnings.length, 1);
});

test('읽기가 실패하면 빈 기록으로 덮어쓰지 않는다', async () => {
	const sdk = fakeSdk({ failRead: true });
	const bridge = createBridge(sdk, fakeWindow());
	await bridge.ready;
	assert.equal(bridge.snapshot(), '');
	assert.equal(bridge.save('{}'), false);
	await tick();
	assert.equal(sdk.calls.filter((c) => c[0] === 'setItem').length, 0);
});

test('준비가 늦으면 기다리지 않고, 늦게 온 기록 위에 쓰지 않는다', async () => {
	const sdk = fakeSdk({ slow: true, stored: { 'saves:u1': '{"skins.cfg":"x"}' } });
	const bridge = createBridge(sdk, fakeWindow());
	const started = Date.now();
	await bridge.ready;
	assert.ok(Date.now() - started < PREPARE_LIMIT_MS + 150);
	assert.equal(bridge.snapshot(), '');  // 게임은 아직 기록이 없다고 보고 시작
	await new Promise((resolve) => setTimeout(resolve, 400));
	assert.equal(bridge.isPrepared(), true);
	assert.equal(bridge.save('{}'), false);  // 그 판의 빈 기록으로 저장된 기록을 지우지 않는다
	assert.equal(sdk.store['saves:u1'], '{"skins.cfg":"x"}');
});

test('안전 영역은 홈 화면 앱과 같은 모양의 문자열', async () => {
	const bridge = createBridge(fakeSdk(), fakeWindow());
	assert.equal(bridge.insets(), '47,0,34,0,393,852');
});

test('점수·행동 기록·진동을 토스 기능으로 보낸다', async () => {
	const sdk = fakeSdk();
	const bridge = createBridge(sdk, fakeWindow());
	await bridge.ready;
	bridge.submitScore(1234);
	bridge.log('game_over', '{"score":1234,"mode":"normal"}');
	bridge.haptic('success');
	await tick();
	assert.deepEqual(sdk.calls.find((c) => c[0] === 'score'), ['score', '1234']);
	assert.deepEqual(sdk.calls.find((c) => c[0] === 'log')[1], { log_name: 'game_over', log_type: 'event', params: { score: 1234, mode: 'normal' } });
	assert.deepEqual(sdk.calls.find((c) => c[0] === 'haptic'), ['haptic', 'success']);
});

test('저장소 쓰기가 실패하면 lost()로 한 번 알린다', async () => {
	const sdk = fakeSdk();
	sdk.Storage.setItem = async () => { throw new Error('write'); };
	const bridge = createBridge(sdk, fakeWindow());
	await bridge.ready;
	bridge.snapshot();
	assert.equal(bridge.save('{}'), true);
	await tick();
	assert.equal(bridge.lost(), true);
	assert.equal(bridge.lost(), false);
});

test('옛 토스 앱에서 SDK가 바로 예외를 던져도 게임 쪽으로 올리지 않는다', async () => {
	const sdk = fakeSdk();
	const boom = () => { throw new Error('UNSUPPORTED_APP_VERSION'); };
	sdk.Game.setLeaderboardScore = boom;
	sdk.Analytics.log = boom;
	sdk.Device.triggerHaptic = boom;
	sdk.SafeArea.get = boom;
	const bridge = createBridge(sdk, fakeWindow());
	await bridge.ready;
	bridge.snapshot();
	sdk.Storage.setItem = boom;
	assert.doesNotThrow(() => {
		bridge.submitScore(10);
		bridge.log('game_over', '{}');
		bridge.haptic('error');
	});
	assert.equal(bridge.insets(), '');
	assert.equal(bridge.save('{}'), false);
});

test('리더보드를 지원하지 않는 토스 앱에서는 내지 않는다', async () => {
	const sdk = fakeSdk();
	sdk.Game.setLeaderboardScore.isSupported = () => false;
	const bridge = createBridge(sdk, fakeWindow());
	bridge.submitScore(10);
	await tick();
	assert.equal(sdk.calls.filter((c) => c[0] === 'score').length, 0);
});

test('토스 앱 밖(일반 브라우저)에서는 다리를 만들지 않는다', () => {
	assert.equal(inTossApp({}), false);
	assert.equal(inTossApp({ ReactNativeWebView: {} }), true);
});

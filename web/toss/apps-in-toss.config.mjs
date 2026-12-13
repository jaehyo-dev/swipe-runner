// 앱인토스(토스 앱 안 미니앱) 묶음 설정 (v0.13.0). `npx ait build`가 읽어 <appName>.ait를 만든다.
// - appName은 앱인토스 콘솔에 등록한 앱 이름과 같아야 한다. swipe-pulse로 확정(2026-12-14 사용자). 등록 뒤에는 못 바꾼다.
// - webBundleDir: tools/toss_build.py가 웹 내보내기 결과로 만드는 폴더(index.html 포함)를 그대로 묶는다.
// - 올리기(ait deploy)는 콘솔 계정과 API 키가 필요해 사람이 직접 한다.
import { defineConfig } from '@apps-in-toss/web-framework/config';

export default defineConfig({
	appName: 'swipe-pulse',
	permissions: [],
	navigationBar: {
		theme: 'dark',
	},
	webView: {
		// 스와이프 게임: 화면이 튕기거나, 옆으로 밀어 뒤로 가기가 되면 안 된다
		bounces: false,
		overScrollMode: 'never',
		allowsBackForwardNavigationGestures: false,
		pullToRefreshEnabled: false,
		allowsInlineMediaPlayback: true,
	},
	webBundleDir: 'bundle',
});

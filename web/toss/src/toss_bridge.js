// 앱인토스 빌드에만 넣는 스크립트 (엔진 스크립트보다 먼저 불러온다). 빌드: npm run build → dist/toss_bridge.js
import { Analytics, Device, Game, SafeArea, Storage, User } from '@apps-in-toss/web-framework';
import { createBridge, inTossApp } from './bridge_core.js';

if (inTossApp(window)) {
	window.swipeToss = createBridge({ Analytics, Device, Game, SafeArea, Storage, User }, window);
}

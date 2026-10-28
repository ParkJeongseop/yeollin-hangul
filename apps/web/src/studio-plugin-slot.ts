/**
 * `@rhwp/hwpctrl/studio-plugin` 별칭의 대상.
 *
 * upstream `main.ts` 의 `resolvePlugin('hwpctrl')` 은 이 모듈을 동적 import 해
 * `hwpctrlStudioPlugin` 을 꺼낸다. 열린한글 빌드(vite.config.ts)는 이 별칭을 여기로 돌려
 * upstream 소스를 고치지 않고 자기 플러그인을 등록한다. 모바일 앱은 hwpctl 호환 API 가 필요 없다.
 */
export { yeollinStudioPlugin as hwpctrlStudioPlugin, yeollinStudioPlugin as default } from './plugin';

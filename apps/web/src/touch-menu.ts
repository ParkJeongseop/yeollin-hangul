/**
 * upstream 메뉴 막대와 도구 상자를 터치 한 번으로 쓰게 한다.
 *
 * upstream 은 마우스를 전제로 한다(메뉴 제목은 mousedown 으로 토글, 열린 상태에서 다른 제목에 mouseenter 하면
 * 전환, 메뉴 항목은 click, 도구 상자·서식 도구 버튼은 mousedown 또는 click 으로 실행).
 * iOS WKWebView 는 탭을 hover 먼저, 그다음 mousedown/click 순으로 흉내 내서 두 번 눌러야 하는 곳이 생긴다:
 *  - 메뉴가 열린 채 다른 제목을 누르면 mouseenter 가 전환한 직후 mousedown 이 토글로 다시 닫는다.
 *  - 메뉴 항목과 도구 상자 버튼은 첫 탭이 hover 강조로 소비되고 mousedown/click 이 오지 않는다.
 *
 * 그래서 이 요소들 위의 탭은 브라우저의 마우스 흉내를 막고(touchend preventDefault), 마우스로 한 번 누른 것과
 * 같은 순서(mousedown → mouseup → click)를 직접 보낸다. upstream 소스와 이벤트 계약은 그대로 쓴다.
 */

/** 손가락이 이만큼 움직이면 탭이 아니라 스크롤로 본다(좁은 화면의 메뉴 막대는 가로로 민다). */
const TAP_SLOP_PX = 10;
const TITLE_SELECTOR = '#menu-bar .menu-title';
const ITEM_SELECTOR = '#menu-bar .md-item[data-cmd], #menu-bar .menu-command[data-cmd]';
/** 도구 상자와 서식 도구 모음의 버튼. 같은 줄의 select·input 은 건드리지 않는다. */
const TOOL_BUTTON_SELECTOR = '#icon-toolbar button, #style-bar button';

interface TapStart {
  target: Element;
  x: number;
  y: number;
}

export function installTouchMenu(root: Document = document): () => void {
  let start: TapStart | null = null;

  const onTouchStart = (event: TouchEvent) => {
    const touch = event.touches.length === 1 ? event.touches[0] : null;
    const target = touch && event.target instanceof Element ? menuTarget(event.target) : null;
    start = touch && target ? { target, x: touch.clientX, y: touch.clientY } : null;
    // 본문 입력창에 초점이 남아 있으면 Android WebView 가 이 탭에 키보드를 다시 올리고, 키보드가 뜨면
    // upstream 이 좁은 화면에서 메뉴 막대를 숨겨 메뉴를 쓸 수 없다. 메뉴를 여는 동안에는 초점을 푼다.
    // 도구 상자 버튼은 입력을 이어 가는 동작(굵게 등)이라 초점을 그대로 둔다.
    if (target && target.closest('#menu-bar')) blurEditable(root);
  };

  const onTouchEnd = (event: TouchEvent) => {
    const began = start;
    start = null;
    if (!began || event.touches.length > 0) return;
    const touch = event.changedTouches[0];
    if (!touch) return;
    if (Math.abs(touch.clientX - began.x) > TAP_SLOP_PX || Math.abs(touch.clientY - began.y) > TAP_SLOP_PX) return;
    if (!began.target.isConnected) return;

    // 브라우저가 이어서 만들 mouseenter/mousedown/click 을 막고 한 번만 직접 보낸다.
    event.preventDefault();
    if (began.target.classList.contains('disabled') || (began.target as HTMLButtonElement).disabled) return;
    // detail 1: upstream 도구 버튼은 detail 0 인 click 을 키보드 입력으로 보고 한 번 더 실행한다.
    for (const type of ['mousedown', 'mouseup', 'click']) {
      began.target.dispatchEvent(new MouseEvent(type, { bubbles: true, cancelable: true, detail: 1 }));
    }
  };

  const onTouchCancel = () => {
    start = null;
  };

  root.addEventListener('touchstart', onTouchStart, { capture: true, passive: true });
  root.addEventListener('touchend', onTouchEnd, { capture: true, passive: false });
  root.addEventListener('touchcancel', onTouchCancel, { capture: true, passive: true });
  return () => {
    root.removeEventListener('touchstart', onTouchStart, true);
    root.removeEventListener('touchend', onTouchEnd, true);
    root.removeEventListener('touchcancel', onTouchCancel, true);
  };
}

/** 탭을 직접 처리할 요소. 하위 메뉴를 여는 `.md-sub` 줄은 브라우저 기본 동작(hover 로 펼침)에 맡긴다. */
function menuTarget(element: Element): Element | null {
  return element.closest(ITEM_SELECTOR) ?? element.closest(TITLE_SELECTOR) ?? element.closest(TOOL_BUTTON_SELECTOR);
}

function blurEditable(root: Document): void {
  const active = root.activeElement;
  if (!(active instanceof HTMLElement)) return;
  if (active instanceof HTMLInputElement || active instanceof HTMLTextAreaElement || active.isContentEditable) {
    active.blur();
  }
}

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { MenuBar } from '@/ui/menu-bar';
import { installTouchMenu } from '../src/touch-menu';

/** upstream index.html 의 메뉴 마크업 계약을 줄인 것. */
const MARKUP = `
  <div id="menu-bar">
    <div class="menu-item" data-menu="file">
      <div class="menu-title">파일</div>
      <div class="menu-dropdown">
        <div class="md-item" data-cmd="file:a"><span class="md-label">A</span></div>
        <div class="md-item" data-cmd="file:off"><span class="md-label">Off</span></div>
      </div>
    </div>
    <div class="menu-item" data-menu="insert">
      <div class="menu-title">입력</div>
      <div class="menu-dropdown">
        <div class="md-item" data-cmd="insert:b"><span class="md-label">B</span></div>
      </div>
    </div>
  </div>
  <div id="icon-toolbar"><button class="tb-btn" id="tool"><span class="tb-label">그림</span></button></div>
  <div id="style-bar"><button id="bold">가</button><select id="font"><option>바탕</option></select></div>
  <div id="body">본문</div>`;

function touch(type: string, target: Element, x = 10, y = 10): Event {
  const event = new Event(type, { bubbles: true, cancelable: true });
  const point = { clientX: x, clientY: y, target };
  Object.defineProperty(event, 'touches', { value: type === 'touchstart' ? [point] : [] });
  Object.defineProperty(event, 'changedTouches', { value: [point] });
  target.dispatchEvent(event);
  return event;
}

function tap(target: Element): Event {
  touch('touchstart', target);
  return touch('touchend', target);
}

describe('touch menu', () => {
  let uninstall: () => void;
  let dispatch: ReturnType<typeof vi.fn>;
  const item = (menu: string) => document.querySelector(`.menu-item[data-menu="${menu}"]`)!;
  const title = (menu: string) => item(menu).querySelector('.menu-title')!;

  beforeEach(() => {
    document.body.innerHTML = MARKUP;
    dispatch = vi.fn();
    const dispatcher = { dispatch, isEnabled: (id: string) => id !== 'file:off' };
    const registry = { getAll: () => [], get: () => undefined };
    new MenuBar(document.getElementById('menu-bar')!, {} as never, dispatcher as never, registry as never);
    uninstall = installTouchMenu(document);
  });

  afterEach(() => uninstall());

  it('제목을 한 번 누르면 열리고 마우스 흉내는 막는다', () => {
    const end = tap(title('file'));
    expect(item('file').classList.contains('open')).toBe(true);
    expect(end.defaultPrevented).toBe(true);
  });

  it('메뉴가 열린 채 다른 제목을 한 번 누르면 그 메뉴로 바뀐다', () => {
    tap(title('file'));
    tap(title('insert'));
    expect(item('file').classList.contains('open')).toBe(false);
    expect(item('insert').classList.contains('open')).toBe(true);
  });

  it('열린 메뉴의 제목을 다시 누르면 닫힌다', () => {
    tap(title('file'));
    tap(title('file'));
    expect(item('file').classList.contains('open')).toBe(false);
  });

  it('항목을 한 번 누르면 명령을 한 번 실행하고 메뉴를 닫는다', () => {
    tap(title('insert'));
    tap(item('insert').querySelector('.md-label')!);
    expect(dispatch).toHaveBeenCalledTimes(1);
    expect(dispatch.mock.calls[0][0]).toBe('insert:b');
    expect(item('insert').classList.contains('open')).toBe(false);
  });

  it('비활성 항목은 실행하지 않는다', () => {
    tap(title('file'));
    tap(item('file').querySelector('[data-cmd="file:off"]')!);
    expect(dispatch).not.toHaveBeenCalled();
  });

  it('도구 상자 버튼은 mousedown 과 click 을 한 번씩 받는다', () => {
    const events: string[] = [];
    const tool = document.getElementById('tool')!;
    for (const type of ['mousedown', 'mouseup', 'click']) {
      tool.addEventListener(type, (event) => events.push(`${type}:${(event as MouseEvent).detail}`));
    }
    const end = tap(tool.querySelector('.tb-label')!);
    expect(events).toEqual(['mousedown:1', 'mouseup:1', 'click:1']);
    expect(end.defaultPrevented).toBe(true);
  });

  it('서식 도구의 버튼은 처리하고 select 는 브라우저에 맡긴다', () => {
    expect(tap(document.getElementById('bold')!).defaultPrevented).toBe(true);
    expect(tap(document.getElementById('font')!).defaultPrevented).toBe(false);
  });

  it('메뉴를 누르면 본문 입력창의 초점을 풀고, 도구 상자 버튼은 초점을 둔다', () => {
    const input = document.createElement('textarea');
    document.body.appendChild(input);
    input.focus();
    tap(document.getElementById('tool')!);
    expect(document.activeElement).toBe(input);
    tap(title('file'));
    expect(document.activeElement).not.toBe(input);
  });

  it('손가락이 움직였으면(스크롤) 건드리지 않는다', () => {
    touch('touchstart', title('file'), 10, 10);
    const end = touch('touchend', title('file'), 60, 10);
    expect(item('file').classList.contains('open')).toBe(false);
    expect(end.defaultPrevented).toBe(false);
  });

  it('메뉴 밖의 탭은 건드리지 않는다', () => {
    const end = tap(document.getElementById('body')!);
    expect(end.defaultPrevented).toBe(false);
  });
});

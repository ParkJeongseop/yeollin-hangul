/**
 * upstream 의 "로컬 글꼴 감지" 확인창을 앱에서는 띄우지 않는다.
 *
 * upstream 은 번들에 없는 글꼴을 쓰는 문서를 열 때마다, 감지 결과가 저장돼 있지 않으면 이 창으로 문서 초기화를
 * 멈추고 묻는다(`main.ts` 의 `promptLocalFontsIfNeeded`). 브라우저·확장 프로그램을 전제로 한 안내라 앱에는 맞지 않고,
 * 휴대폰에는 감지할 한글 글꼴도 거의 없다. `?url=` 로 여는 경로에는 이 창을 끄는 공개 옵션이 없어서
 * (`suppressDialogs` 는 `rhwpStudio.loadFile` 에만 있다), 창이 붙는 순간 "대체 글꼴로 보기"를 대신 누른다.
 * 번들 글꼴로 바로 표시하는 upstream 의 기존 선택지를 그대로 쓰는 것이다.
 *
 * upstream 에 embed 모드용 억제 옵션이 생기면 이 파일을 없앤다(docs/UPSTREAM.md).
 */
import { t } from '@/i18n/index.ts';

const TITLE_KEY = 'dialog.localFontsModal.title.text';

export function installFontPromptAutoAnswer(root: Document = document): () => void {
  const answer = (node: Node) => {
    if (!(node instanceof HTMLElement) || !node.classList.contains('modal-overlay')) return;
    const title = node.querySelector('.dialog-title');
    if (!title?.textContent?.includes(t(TITLE_KEY))) return;
    // 바닥글의 기본(primary) 버튼은 "로컬 글꼴 감지", 나머지 하나가 "대체 글꼴로 보기"다.
    const substitute = node.querySelector<HTMLButtonElement>('.dialog-footer .dialog-btn:not(.dialog-btn-primary)');
    substitute?.click();
  };

  const observer = new MutationObserver((records) => {
    for (const record of records) record.addedNodes.forEach(answer);
  });
  observer.observe(root.body, { childList: true });
  return () => observer.disconnect();
}

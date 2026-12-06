/**
 * 열린한글 studio 플러그인.
 *
 * upstream rhwp-studio 는 `?chrome=embed` 로 띄우고(파일 열기·저장·인쇄 등 문서 수명주기 명령을
 * 숨긴다), 이 플러그인이 그 자리를 네이티브 브리지로 잇는다. upstream 소스는 수정하지 않는다.
 *  - 문서 열기: 네이티브가 `?url=&filename=` 으로 upstream 의 기존 로드 경로를 쓴다.
 *  - 저장/공유/인쇄/PDF: 이 파일의 `ext:yeollin-*` 명령이 바이트·인쇄 DOM 을 만들고 네이티브에 넘긴다.
 *
 * 등록 경로는 docs/UPSTREAM.md 의 "플러그인 슬롯" 절을 본다.
 */
import { PLUGIN_API_VERSION, type PluginHost, type PluginSurface, type StudioPlugin } from '@/plugin/types';
import type { CommandServices, EditorContext } from '@/command/types';
import { buildContentLossNotice, type DocumentExportArtifact } from '@/core/export-content-loss';
import { showToast } from '@/ui/toast';
import { t } from '@/i18n/index.ts';
import {
  BRIDGE_PROTOCOL_VERSION,
  type ContentLossSummary,
  type NativeCommandId,
  type SaveFormat,
  type SourceFormat,
} from './bridge/protocol';
import { BridgeRequestError, installBridge, type NativeBridge } from './bridge/transport';
import { base64ToBytes, bytesToBase64 } from './encoding';
import {
  defaultSaveFormat,
  normalizeSourceFormat,
  replaceExtension,
  resolveSaveMode,
  saveFormatFromFileName,
} from './save-policy';
import { preparePrintDocument } from './print-document';
import { installTouchMenu } from './touch-menu';
import { installFontPromptAutoAnswer } from './font-prompt';
import { installUserFonts } from './user-fonts';
import { renderDocumentThumbnail } from './thumbnail';
import { msg } from './messages';

/** upstream `main.ts` 의 플러그인 allowlist 가 받아 주는 id. docs/UPSTREAM.md 참고. */
export const STUDIO_PLUGIN_SLOT_ID = 'hwpctrl';

const COMMAND_IDS = {
  save: 'ext:yeollin-save',
  saveAs: 'ext:yeollin-save-as',
  saveAsHwp: 'ext:yeollin-save-as-hwp',
  saveAsHwpx: 'ext:yeollin-save-as-hwpx',
  share: 'ext:yeollin-share',
  print: 'ext:yeollin-print',
  exportPdf: 'ext:yeollin-export-pdf',
} as const satisfies Record<NativeCommandId, `ext:${string}`>;

/** services 를 얻기 위한 내부 명령. 메뉴에 노출하지 않는다. */
const PROBE_COMMAND_ID = 'ext:yeollin-probe';
const READY_POLL_MS = 50;
const READY_TIMEOUT_MS = 30_000;
/** 문서를 연 직후에는 글꼴과 그림이 아직 들어오는 중이다. 조금 기다렸다가 썸네일을 만든다. */
const THUMBNAIL_DELAY_MS = 1500;

interface StudioGlobal {
  notifySaved(fileName?: string): Promise<{ ok: true; wasDirty: boolean }>;
}

interface Session {
  fileName: string;
  /** 지금 열린 파일(또는 마지막으로 저장한 파일)의 형식. 원본 덮어쓰기 판단의 기준이다. */
  targetFormat: SaveFormat | null;
  canSaveInPlace: boolean;
  dirty: boolean;
  busy: boolean;
}

export const yeollinStudioPlugin: StudioPlugin = {
  id: STUDIO_PLUGIN_SLOT_ID,
  apiVersion: PLUGIN_API_VERSION,
  activate(host: PluginHost): Promise<PluginSurface> {
    return new YeollinHost(host, installBridge()).activate();
  },
};

class YeollinHost {
  private services: CommandServices | null = null;
  private readonly session: Session = {
    fileName: fileNameFromLocation(),
    targetFormat: saveFormatFromFileName(fileNameFromLocation()),
    canSaveInPlace: false,
    dirty: false,
    busy: false,
  };

  constructor(
    private readonly host: PluginHost,
    private readonly bridge: NativeBridge,
  ) {}

  async activate(): Promise<PluginSurface> {
    this.registerCommands();
    this.installImageInsertInterception();
    installTouchMenu();
    installFontPromptAutoAnswer();
    void installUserFonts()
      .then((faces) => {
        if (faces > 0) this.bridge.notify('app.log', { level: 'info', message: `user fonts registered faces=${faces}` });
      })
      .catch((error) => console.warn('[yeollin] 사용자 글꼴을 연결하지 못했습니다.', error));
    this.host.events.on('document-dirty-changed', (payload) => {
      this.session.dirty = Boolean((payload as { dirty?: boolean } | undefined)?.dirty);
      this.publishState();
    });
    this.host.onDocumentSwap(() => {
      this.publishState();
      this.scheduleThumbnail();
    });
    this.bridge.on('document.opened', (payload) => {
      this.session.fileName = payload.fileName;
      this.session.targetFormat = saveFormatFromFileName(payload.fileName);
      this.session.canSaveInPlace = payload.canSaveInPlace;
      this.publishState();
    });
    this.bridge.on('document.new', () => {
      void this.createBlankDocumentWhenReady();
    });
    this.bridge.on('command', ({ id }) => {
      const commandId = COMMAND_IDS[id];
      if (!commandId) return;
      this.host.automation.execute(commandId, undefined, { allowDialog: true });
    });

    try {
      const info = await this.bridge.request(
        'app.ready',
        { protocol: BRIDGE_PROTOCOL_VERSION, studioVersion: __APP_VERSION__, webVersion: __YEOLLIN_WEB_VERSION__ },
        { timeoutMs: 10_000 },
      );
      document.documentElement.dataset.yeollinPlatform = info.platform;
    } catch (error) {
      console.warn('[yeollin] 네이티브 셸 응답이 없습니다. 브라우저 모드로 계속합니다.', error);
    }

    return {
      save: () => this.host.automation.execute(COMMAND_IDS.save, undefined, { allowDialog: true }),
      state: () => ({ ...this.session, platform: this.bridge.platform }),
    };
  }

  private registerCommands(): void {
    const automation = this.host.automation;
    const hasDocument = (ctx: EditorContext) => ctx.hasDocument;

    automation.registerCommand({
      id: PROBE_COMMAND_ID,
      label: '열린한글 상태 확인',
      execute: (services) => {
        this.services = services;
      },
    });

    const commands: Array<{ id: `ext:${string}`; label: string; run: (services: CommandServices) => Promise<void> }> = [
      { id: COMMAND_IDS.save, label: msg('save'), run: (s) => this.save(s, 'save') },
      { id: COMMAND_IDS.saveAs, label: msg('saveAs'), run: (s) => this.save(s, 'saveAs') },
      { id: COMMAND_IDS.saveAsHwp, label: msg('saveAsHwp'), run: (s) => this.save(s, 'saveAs', 'hwp') },
      { id: COMMAND_IDS.saveAsHwpx, label: msg('saveAsHwpx'), run: (s) => this.save(s, 'saveAs', 'hwpx') },
      { id: COMMAND_IDS.share, label: msg('share'), run: (s) => this.share(s) },
      { id: COMMAND_IDS.exportPdf, label: msg('exportPdf'), run: (s) => this.print(s, 'pdf') },
      { id: COMMAND_IDS.print, label: msg('print'), run: (s) => this.print(s, 'print') },
    ];

    for (const command of commands) {
      automation.registerCommand({
        id: command.id,
        label: command.label,
        canExecute: hasDocument,
        execute: (services) => {
          this.services = services;
          void this.exclusive(() => command.run(services));
        },
      });
    }
    // 파일 메뉴 맨 위에 역순으로 꽂아 위 배열 순서대로 보이게 한다.
    for (const command of [...commands].reverse()) {
      automation.addMenuItem({ menuId: 'file', commandId: command.id, position: 'top' });
    }
  }

  private async exclusive(task: () => Promise<void>): Promise<void> {
    if (this.session.busy) {
      showToast({ message: msg('busy'), durationMs: 2500 });
      return;
    }
    this.session.busy = true;
    try {
      await task();
    } catch (error) {
      if (error instanceof BridgeRequestError && error.cancelled) return;
      const message = error instanceof Error ? error.message : String(error);
      console.error('[yeollin]', error);
      showToast({ message: msg('failed', { detail: message }), durationMs: 6000 });
      this.bridge.notify('app.log', { level: 'error', message });
    } finally {
      this.session.busy = false;
    }
  }

  private async save(services: CommandServices, mode: 'save' | 'saveAs', explicit?: SaveFormat): Promise<void> {
    flushPagination(services, 'save');
    const wasm = services.wasm;
    const currentFormat = this.session.targetFormat;
    const format = explicit ?? currentFormat ?? defaultSaveFormat(normalizeSourceFormat(wasm.getSourceFormat()));
    // 지금 파일과 다른 형식이거나 HML 원본처럼 덮어쓸 형식이 없으면 원본 경로에 쓰지 않는다.
    const effectiveMode = resolveSaveMode(mode, currentFormat, format);
    const artifact = exportDocument(services, format);
    const fileName = replaceExtension(this.session.fileName || wasm.fileName, format);

    const result = await this.bridge.request('document.save', {
      mode: effectiveMode,
      format,
      fileName,
      data: bytesToBase64(artifact.bytes),
      contentLoss: summarizeContentLoss(artifact),
      dropsPassword: wasm.requiresPasswordForSave,
    });
    if (!result.saved) return;

    const savedName = result.fileName ?? fileName;
    this.session.fileName = savedName;
    this.session.targetFormat = saveFormatFromFileName(savedName) ?? format;
    if (typeof result.canSaveInPlace === 'boolean') this.session.canSaveInPlace = result.canSaveInPlace;
    await studioGlobal()?.notifySaved(savedName);
    services.refreshDocumentStatus();
    showToast({ message: msg('saved', { name: savedName }), durationMs: 2500 });
    this.publishState();
    this.scheduleThumbnail(0);
  }

  private thumbnailTimer: ReturnType<typeof setTimeout> | null = null;

  /** 첫 쪽 그림을 네이티브에 보낸다. 홈의 최근 문서 목록이 미리보기 그림이 없는 문서에 쓴다. */
  private scheduleThumbnail(delayMs = THUMBNAIL_DELAY_MS): void {
    if (!this.bridge.isNative) return;
    if (this.thumbnailTimer !== null) clearTimeout(this.thumbnailTimer);
    this.thumbnailTimer = setTimeout(() => {
      this.thumbnailTimer = null;
      try {
        this.host.automation.execute(PROBE_COMMAND_ID);
        const wasm = this.services?.wasm;
        if (!wasm || !this.host.borrowDocument()) return;
        const data = renderDocumentThumbnail(wasm);
        if (data) this.bridge.notify('document.thumbnail', { mimeType: 'image/jpeg', data });
      } catch (error) {
        console.warn('[yeollin] 썸네일을 만들지 못했습니다.', error);
      }
    }, delayMs);
  }

  private async share(services: CommandServices): Promise<void> {
    flushPagination(services, 'share');
    const format = this.session.targetFormat ?? defaultSaveFormat(normalizeSourceFormat(services.wasm.getSourceFormat()));
    const artifact = exportDocument(services, format);
    await this.bridge.request('document.share', {
      format,
      fileName: replaceExtension(this.session.fileName || services.wasm.fileName, format),
      data: bytesToBase64(artifact.bytes),
      contentLoss: summarizeContentLoss(artifact),
    });
  }

  private async print(services: CommandServices, kind: 'print' | 'pdf'): Promise<void> {
    flushPagination(services, kind === 'pdf' ? 'print-pdf' : 'print');
    const started = performance.now();
    const prepared = await preparePrintDocument(services);
    if (!prepared) return;
    this.bridge.notify('app.log', {
      level: 'info',
      message: `print prepared pages=${prepared.pageCount} size=${prepared.pageWidthMm}x${prepared.pageHeightMm}mm in ${Math.round(performance.now() - started)}ms`,
    });
    const page = {
      pageCount: prepared.pageCount,
      pageWidthMm: prepared.pageWidthMm,
      pageHeightMm: prepared.pageHeightMm,
    };
    const baseName = this.session.fileName || services.wasm.fileName;
    try {
      if (kind === 'print') {
        await this.bridge.request('document.print', { jobName: baseName, ...page });
      } else {
        await this.bridge.request('document.exportPdf', { fileName: replaceExtension(baseName, 'pdf'), ...page });
      }
    } finally {
      prepared.dispose();
    }
  }

  /**
   * upstream 의 그림 넣기(`insert:image`)는 DOM 에 붙지 않은 `<input type=file>` 을 코드로 누른다.
   * iOS WKWebView 에서는 이 방식으로 사진 선택기가 뜨지 않으므로, 네이티브 셸에서는 도구 상자·메뉴의
   * 그림 넣기 버튼을 가로채 네이티브 선택기로 이미지를 받고 upstream 그림 배치 모드로 넘긴다.
   * 도구 상자는 mousedown, 메뉴는 click 으로 명령을 실행하므로 둘 다 capture 단계에서 먼저 받는다.
   */
  private installImageInsertInterception(): void {
    if (!this.bridge.isNative) return;
    const isInsertImage = (event: Event) =>
      event.target instanceof Element && event.target.closest('[data-cmd="insert:image"]') !== null;
    const swallow = (event: Event) => {
      if (!isInsertImage(event)) return;
      event.preventDefault();
      event.stopImmediatePropagation();
    };
    for (const type of ['pointerdown', 'mousedown', 'pointerup', 'mouseup']) {
      document.addEventListener(type, swallow, true);
    }
    document.addEventListener('click', (event) => {
      if (!isInsertImage(event)) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      void this.exclusive(() => this.insertImageFromNative());
    }, true);
  }

  private async insertImageFromNative(): Promise<void> {
    this.host.automation.execute(PROBE_COMMAND_ID);
    const inputHandler = this.services?.getInputHandler();
    if (!inputHandler || !this.host.borrowDocument()) return;
    const picked = await this.bridge.request('media.pickImage', { purpose: 'insert' });
    const bytes = base64ToBytes(picked.data);
    const { width, height } = await measureImage(bytes, picked.mimeType);
    const ext = picked.mimeType.split('/')[1] === 'jpeg' ? 'jpg' : picked.mimeType.split('/')[1];
    inputHandler.enterImagePlacementMode(bytes, ext, width, height, picked.name);
    this.bridge.notify('app.log', { level: 'info', message: `image placement ready ${width}x${height} ${picked.mimeType}` });
    showToast({ message: t('command.insert.execute.message'), durationMs: 3500 });
  }

  private publishState(): void {
    let pageCount = 0;
    let sourceFormat: SourceFormat = 'unknown';
    const lease = this.host.borrowDocument();
    if (lease) {
      try {
        this.host.read((doc) => {
          pageCount = doc.pageCount();
          sourceFormat = normalizeSourceFormat(doc.getSourceFormat());
        });
      } catch (error) {
        console.warn('[yeollin] 문서 상태를 읽지 못했습니다.', error);
      }
    }
    this.bridge.notify('document.stateChanged', {
      dirty: this.session.dirty,
      hasDocument: lease !== null,
      pageCount,
      fileName: this.session.fileName,
      sourceFormat,
    });
  }

  /**
   * 새 문서는 upstream 초기화(WASM·캔버스·입력기)가 끝난 뒤에만 만들 수 있다.
   * upstream 이 공개 ready 신호를 아직 주지 않아 InputHandler 생성 여부로 판정한다.
   * (upstream 에 `rhwpStudio.ready()` 가 생기면 그것으로 바꾼다 — docs/UPSTREAM.md)
   */
  private async createBlankDocumentWhenReady(): Promise<void> {
    const deadline = Date.now() + READY_TIMEOUT_MS;
    while (Date.now() < deadline) {
      this.host.automation.execute(PROBE_COMMAND_ID);
      if (this.services?.getInputHandler()) {
        // 새 문서는 아직 파일이 없다. 첫 저장은 항상 다른 이름으로 저장이다.
        // 문서 교체 알림(publishState)보다 먼저 세션을 맞춘다.
        this.session.fileName = this.session.fileName || msg('newDocumentName');
        this.session.targetFormat = null;
        this.session.canSaveInPlace = false;
        this.host.createBlankDocument();
        return;
      }
      await delay(READY_POLL_MS);
    }
    showToast({ message: msg('editorNotReady'), durationMs: 0 });
  }
}

function measureImage(bytes: Uint8Array, mimeType: string): Promise<{ width: number; height: number }> {
  const url = URL.createObjectURL(new Blob([bytes as BlobPart], { type: mimeType }));
  return new Promise<{ width: number; height: number }>((resolve, reject) => {
    const image = new Image();
    image.onload = () => {
      if (image.naturalWidth > 0 && image.naturalHeight > 0) {
        resolve({ width: image.naturalWidth, height: image.naturalHeight });
      } else {
        reject(new Error(msg('imageSizeUnknown')));
      }
    };
    image.onerror = () => reject(new Error(msg('imageUnreadable')));
    image.src = url;
  }).finally(() => URL.revokeObjectURL(url));
}

function exportDocument(services: CommandServices, format: SaveFormat): DocumentExportArtifact {
  return format === 'hwpx' ? services.wasm.exportHwpxWithReport() : services.wasm.exportHwpWithReport();
}

function summarizeContentLoss(artifact: DocumentExportArtifact): ContentLossSummary {
  return {
    count: artifact.contentLoss.losses.length,
    notice: buildContentLossNotice(artifact.contentLoss),
  };
}

function flushPagination(services: CommandServices, reason: string): void {
  const handler = services.getInputHandler();
  if (!handler) return;
  handler.flushDeferredPaginationIfNeeded(reason);
  if (handler.hasDeferredPaginationPending()) {
    throw new Error(msg('paginationFailed', { detail: reason }));
  }
}

function fileNameFromLocation(): string {
  return new URLSearchParams(window.location.search).get('filename') ?? '';
}

function studioGlobal(): StudioGlobal | undefined {
  return (window as unknown as { rhwpStudio?: StudioGlobal }).rhwpStudio;
}

function delay(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

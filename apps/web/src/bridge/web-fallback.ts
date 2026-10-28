import type { BridgeRequests, RequestMethod } from './protocol';
import { base64ToBytes, bytesToBase64 } from '../encoding';

/**
 * 네이티브 셸 없이 데스크톱 브라우저(`pnpm dev`)에서 열었을 때의 대체 동작.
 * 개발 확인용이며 제품 동작의 기준은 네이티브 구현이다.
 */
export async function handleWebFallbackRequest<M extends RequestMethod>(
  method: M,
  params: BridgeRequests[M]['params'],
): Promise<BridgeRequests[M]['result']> {
  switch (method) {
    case 'app.ready':
      return { platform: 'web', appVersion: 'dev' } as BridgeRequests[M]['result'];
    case 'document.save':
    case 'document.share': {
      const p = params as BridgeRequests['document.save']['params'];
      downloadBytes(base64ToBytes(p.data), p.fileName);
      return (method === 'document.save'
        ? { saved: true, fileName: p.fileName, canSaveInPlace: false }
        : { completed: true }) as BridgeRequests[M]['result'];
    }
    case 'document.print':
    case 'document.exportPdf':
      window.print();
      return { completed: true } as BridgeRequests[M]['result'];
    case 'media.pickImage':
      return (await pickImageInBrowser()) as BridgeRequests[M]['result'];
    default:
      throw new Error(`지원하지 않는 브리지 메서드: ${String(method)}`);
  }
}

function pickImageInBrowser(): Promise<BridgeRequests['media.pickImage']['result']> {
  return new Promise((resolve, reject) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/png,image/jpeg,image/gif,image/bmp,image/webp';
    input.onchange = async () => {
      const file = input.files?.[0];
      if (!file) {
        reject(Object.assign(new Error('취소'), { code: 'cancelled' }));
        return;
      }
      const bytes = new Uint8Array(await file.arrayBuffer());
      resolve({ name: file.name, mimeType: file.type as BridgeRequests['media.pickImage']['result']['mimeType'], data: bytesToBase64(bytes) });
    };
    input.click();
  });
}

function downloadBytes(bytes: Uint8Array, fileName: string): void {
  const blob = new Blob([bytes as BlobPart], { type: 'application/octet-stream' });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = fileName;
  anchor.click();
  setTimeout(() => URL.revokeObjectURL(url), 30_000);
}

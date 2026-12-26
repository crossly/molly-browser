import { webview } from '@kit.ArkWeb';
import { fileIo } from '@kit.CoreFileKit';
import { OfflinePageItem } from '../model/BrowserTypes';
import { tr } from '../theme/I18n';

export class OfflineArchiveService {
  public static async savePage(
    controller: webview.WebviewController,
    offlineDir: string,
    title: string,
    url: string
  ): Promise<OfflinePageItem | null> {
    if (!url || !url.startsWith('http')) { return null; }
    try { if (!fileIo.accessSync(offlineDir)) { fileIo.mkdirSync(offlineDir, true); } } catch (_e) {}
    const id = `off_${Date.now()}`;
    const targetPath = `${offlineDir}/${id}.mht`;
    try {
      const savedPath = await controller.storeWebArchive(targetPath, false);
      const finalPath = savedPath && savedPath.length > 0 ? savedPath : targetPath;
      return { id: id, title: title.trim().length > 0 ? title.trim() : url, url: url, filePath: finalPath };
    } catch (_e) {
      return null;
    }
  }

  public static isAllowedArchiveUrl(url: string, offlineDir: string): boolean {
    if (!url || !offlineDir) { return false; }
    const trimmed = url.trim();
    if (!trimmed.toLowerCase().startsWith('file://')) { return false; }
    if (trimmed.indexOf('?') >= 0 || trimmed.indexOf('#') >= 0 || trimmed.indexOf('\0') >= 0) { return false; }
    let rawPath = trimmed.substring(7);
    try { rawPath = decodeURIComponent(rawPath); } catch (_e) { return false; }
    if (rawPath.indexOf('\\') >= 0 || rawPath.indexOf('\0') >= 0) { return false; }
    const normBase = offlineDir.replace(/\/+$/, '');
    if (normBase.length === 0) { return false; }
    const prefix = `${normBase}/`;
    if (!rawPath.startsWith(prefix)) { return false; }
    const rel = rawPath.substring(prefix.length);
    if (rel.length === 0 || rel.indexOf('/') >= 0 || rel === '.' || rel === '..' || rel.indexOf('..') >= 0) {
      return false;
    }
    const lowerRel = rel.toLowerCase();
    return lowerRel.endsWith('.mht') || lowerRel.endsWith('.mhtml');
  }

  public static deleteArchiveFile(filePath: string): void {
    if (!filePath || filePath.length === 0) { return; }
    try {
      if (fileIo.accessSync(filePath)) { fileIo.unlinkSync(filePath); }
    } catch (_e) {}
  }

  public static describeWebResources(resources: Array<string>): string {
    if (!resources || resources.length === 0) { return tr('网页扩展权限', 'Web Device Permissions'); }
    const labels: string[] = [];
    for (let i = 0; i < resources.length; i++) {
      const r = resources[i].toUpperCase();
      if (r.indexOf('VIDEO') >= 0 || r.indexOf('CAMERA') >= 0) { labels.push(tr('摄像头', 'Camera')); }
      else if (r.indexOf('AUDIO') >= 0 || r.indexOf('MICROPHONE') >= 0) { labels.push(tr('麦克风', 'Microphone')); }
      else if (r.indexOf('SENSOR') >= 0) { labels.push(tr('传感器', 'Sensors')); }
      else if (r.indexOf('MIDI') >= 0) { labels.push(tr('MIDI 音频设备', 'MIDI Devices')); }
      else if (r.indexOf('CLIPBOARD') >= 0) { labels.push(tr('剪贴板', 'Clipboard')); }
      else { labels.push(tr('网页设备能力', 'Web Hardware Access')); }
    }
    return labels.join(tr('、', ', '));
  }
}

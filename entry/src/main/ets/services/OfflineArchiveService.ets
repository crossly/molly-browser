import { webview } from '@kit.ArkWeb';
import { fileIo } from '@kit.CoreFileKit';
import { OfflinePageItem } from '../model/BrowserTypes';

export class OfflineArchiveService {
  public static ensureDir(dirPath: string): void {
    try {
      if (!fileIo.accessSync(dirPath)) { fileIo.mkdirSync(dirPath, true); }
    } catch (_e) {}
  }

  public static async savePage(
    controller: webview.WebviewController,
    offlineDir: string,
    title: string,
    url: string
  ): Promise<OfflinePageItem | null> {
    if (!url || !url.startsWith('http')) { return null; }
    OfflineArchiveService.ensureDir(offlineDir);
    const id = `off_${Date.now()}`;
    const targetPath = `${offlineDir}/${id}.mht`;
    try {
      const savedPath = await controller.storeWebArchive(targetPath, false);
      const finalPath = savedPath && savedPath.length > 0 ? savedPath : targetPath;
      return {
        id: id,
        title: title.trim().length > 0 ? title.trim() : url,
        url: url,
        filePath: finalPath,
        savedAt: Date.now()
      };
    } catch (_e) {
      return null;
    }
  }

  public static deleteArchiveFile(filePath: string): void {
    if (!filePath || filePath.length === 0) { return; }
    try {
      if (fileIo.accessSync(filePath)) { fileIo.unlinkSync(filePath); }
    } catch (_e) {}
  }

  public static isTranslatedUrl(url: string): boolean {
    return url.indexOf('fanyi.baidu.com/transpage') >= 0;
  }

  public static buildTranslateToggleUrl(url: string): string {
    if (!url || !url.startsWith('http')) { return ''; }
    if (OfflineArchiveService.isTranslatedUrl(url)) {
      const qIdx = url.indexOf('query=');
      if (qIdx >= 0) {
        const rest = url.substring(qIdx + 6);
        const amp = rest.indexOf('&');
        const encoded = amp >= 0 ? rest.substring(0, amp) : rest;
        try { return decodeURIComponent(encoded); } catch (_e) { return encoded; }
      }
      return url;
    }
    return `https://fanyi.baidu.com/transpage?query=${encodeURIComponent(url)}&from=auto&to=zh&source=url&render=1`;
  }

  public static describeWebResources(resources: Array<string>): string {
    if (!resources || resources.length === 0) { return '网页扩展权限'; }
    const labels: string[] = [];
    for (let i = 0; i < resources.length; i++) {
      const r = resources[i].toUpperCase();
      if (r.indexOf('VIDEO') >= 0 || r.indexOf('CAMERA') >= 0) { labels.push('摄像头'); }
      else if (r.indexOf('AUDIO') >= 0 || r.indexOf('MICROPHONE') >= 0) { labels.push('麦克风'); }
      else if (r.indexOf('SENSOR') >= 0) { labels.push('传感器'); }
      else if (r.indexOf('MIDI') >= 0) { labels.push('MIDI 音频设备'); }
      else if (r.indexOf('CLIPBOARD') >= 0) { labels.push('剪贴板'); }
      else { labels.push('网页设备能力'); }
    }
    return labels.join('、');
  }
}

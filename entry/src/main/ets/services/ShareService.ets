import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common, Want, wantConstant } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { tr } from '../theme/I18n';

// Known multi-handler file types whose exact MIME narrows HarmonyOS BMS skill scanning
// so the system App Chooser pops up noticeably faster without hijacking unknown/package files.
const FAST_MIME_MAP: Record<string, string> = {
  '.pdf': 'application/pdf',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.bmp': 'image/bmp',
  '.mp4': 'video/mp4',
  '.mkv': 'video/x-matroska',
  '.mp3': 'audio/mpeg',
  '.m4a': 'audio/mp4a-latm',
  '.wav': 'audio/x-wav',
  '.txt': 'text/plain',
  '.html': 'text/html',
  '.htm': 'text/html',
  '.csv': 'text/csv',
  '.doc': 'application/msword',
  '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  '.xls': 'application/vnd.ms-excel',
  '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  '.ppt': 'application/vnd.ms-powerpoint',
  '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  '.zip': 'application/zip',
  '.rar': 'application/vnd.rar',
  '.7z': 'application/x-7z-compressed'
};

export class ShareService {
  private static showShare(context: common.UIAbilityContext, data: systemShare.SharedData, mode: systemShare.SharePreviewMode): boolean {
    const controller = new systemShare.ShareController(data);
    controller.show(context, { previewMode: mode, selectionMode: systemShare.SelectionMode.SINGLE }).catch(() => {});
    return true;
  }

  public static resolveMimeType(fileName: string, serverMime: string = ''): string {
    const cleanServer = (serverMime || '').split(';')[0].trim().toLowerCase();
    const isGeneric = cleanServer.length === 0 || cleanServer === '*/*' ||
      cleanServer === 'application/octet-stream' || cleanServer === 'binary/octet-stream';
    if (!isGeneric) { return cleanServer; }

    const dot = fileName.lastIndexOf('.');
    const ext = dot >= 0 ? fileName.substring(dot).toLowerCase() : '';
    if (ext.length > 1) {
      const mapped = FAST_MIME_MAP[ext];
      if (mapped) { return mapped; }
    }
    return cleanServer.length > 0 ? cleanServer : '*/*';
  }

  public static shareWebPage(ctx: common.UIAbilityContext | undefined, title: string, url: string): boolean {
    if (!ctx || !url || url.trim().length === 0) { return false; }
    try {
      const cleanUrl = url.trim();
      const cleanTitle = title.trim().length > 0 ? title.trim() : cleanUrl;
      const data = new systemShare.SharedData({
        utd: utd.UniformDataType.HYPERLINK, content: cleanUrl, title: cleanTitle, description: cleanUrl
      });
      return ShareService.showShare(ctx, data, systemShare.SharePreviewMode.DEFAULT);
    } catch (_e) {
      return false;
    }
  }

  // Always opens HarmonyOS system candidate app chooser ("选择打开方式") with minimal latency:
  // - Zero synchronous fileIo/UTD blocking before firing startAbility IPC
  // - Exact MIME for common docs/media/archives to shrink BMS skill scan
  // - Keeps 'application/octet-stream'/'*/*' for .hap/.apk/unknown binaries so all candidate apps appear
  // - Explicit showDefaultPicker params prevent jumping straight into a single wrong default app
  public static async openLocalFile(
    ctx: common.UIAbilityContext | undefined,
    filePath: string,
    fileName: string,
    serverMime: string
  ): Promise<boolean> {
    if (!ctx || !filePath || filePath.trim().length === 0) { return false; }

    const uri = fileUri.getUriFromPath(filePath);
    const mime = ShareService.resolveMimeType(fileName || filePath, serverMime);

    const launchPicker = async (targetType: string): Promise<boolean> => {
      try {
        const want: Want = {
          action: 'ohos.want.action.viewData',
          uri: uri,
          type: targetType,
          flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION,
          parameters: {
            'ohos.ability.params.showDefaultPicker': true,
            'ability.params.showDefaultPicker': true
          }
        };
        await ctx.startAbility(want);
        return true;
      } catch (_e) {
        return false;
      }
    };

    if (await launchPicker(mime)) { return true; }
    if (mime !== '*/*' && await launchPicker('*/*')) { return true; }
    return false;
  }

  public static shareLocalFile(ctx: common.UIAbilityContext | undefined, filePath: string, fileName: string): boolean {
    if (!ctx || !filePath || filePath.trim().length === 0) { return false; }
    try {
      if (!fileIo.accessSync(filePath)) { return false; }
      const uri = fileUri.getUriFromPath(filePath);
      const dot = fileName.lastIndexOf('.');
      const ext = dot >= 0 ? fileName.substring(dot) : '';
      let dataType: string = utd.UniformDataType.FILE;
      if (ext.length > 1) {
        try {
          const resolved = utd.getUniformDataTypeByFilenameExtension(ext);
          if (resolved && resolved.length > 0) { dataType = resolved; }
        } catch (_err) {}
      }
      const data = new systemShare.SharedData({
        utd: dataType, uri: uri, title: fileName.length > 0 ? fileName : tr('下载文件', 'Downloaded File')
      });
      return ShareService.showShare(ctx, data, systemShare.SharePreviewMode.DETAIL);
    } catch (_e) {
      return false;
    }
  }
}

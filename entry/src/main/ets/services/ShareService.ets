import { systemShare } from '@kit.ShareKit';
import { filePreview } from '@kit.PreviewKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common, wantConstant } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';

const EXT_MIME_MAP: Record<string, string> = {
  '.pdf': 'application/pdf',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.bmp': 'image/bmp',
  '.svg': 'image/svg+xml',
  '.mp4': 'video/mp4',
  '.mkv': 'video/x-matroska',
  '.ts': 'video/mp2ts',
  '.mp3': 'audio/mpeg',
  '.m4a': 'audio/mp4a-latm',
  '.aac': 'audio/aac',
  '.ogg': 'audio/ogg',
  '.wav': 'audio/x-wav',
  '.txt': 'text/plain',
  '.html': 'text/html',
  '.htm': 'text/html',
  '.xml': 'text/xml',
  '.csv': 'text/csv',
  '.json': 'application/json',
  '.doc': 'application/msword',
  '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  '.xls': 'application/vnd.ms-excel',
  '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  '.ppt': 'application/vnd.ms-powerpoint',
  '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  '.zip': 'application/zip',
  '.rar': 'application/vnd.rar',
  '.7z': 'application/x-7z-compressed',
  '.hap': 'application/vnd.ohos.hap',
  '.apk': 'application/vnd.android.package-archive'
};

const PREVIEWABLE_MIMES: Set<string> = new Set<string>([
  'application/pdf', 'image/jpeg', 'image/png', 'image/gif', 'image/webp', 'image/bmp', 'image/svg+xml',
  'video/mp4', 'video/x-matroska', 'video/mp2ts',
  'audio/mpeg', 'audio/mp4a-latm', 'audio/aac', 'audio/ogg', 'audio/x-wav',
  'text/plain', 'text/html', 'text/xml', 'text/csv',
  'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint', 'application/vnd.openxmlformats-officedocument.presentationml.presentation'
]);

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
      const mapped = EXT_MIME_MAP[ext];
      if (mapped) { return mapped; }
      try {
        const typeId = utd.getUniformDataTypeByFilenameExtension(ext);
        if (typeId && typeId.length > 0) {
          const desc = utd.getTypeDescriptor(typeId);
          if (desc && desc.mimeTypes && desc.mimeTypes.length > 0 && desc.mimeTypes[0].length > 0) {
            return desc.mimeTypes[0];
          }
        }
      } catch (_e) {}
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

  // Instant file opening:
  // 1) Uses HarmonyOS native PreviewKit (filePreview.openPreview) for previewable docs/media (~100ms, zero chooser scan)
  // 2) Falls back to exact-MIME startAbility (narrows system App Chooser candidates to 1-3 apps instead of full-device scan)
  // 3) Final fallback to '*/*' if no handler registered for the exact MIME
  public static async openLocalFile(
    ctx: common.UIAbilityContext | undefined,
    filePath: string,
    fileName: string,
    serverMime: string
  ): Promise<boolean> {
    if (!ctx || !filePath || filePath.trim().length === 0) { return false; }
    try {
      if (!fileIo.accessSync(filePath)) { return false; }
    } catch (_e) {
      return false;
    }

    const uri = fileUri.getUriFromPath(filePath);
    const mime = ShareService.resolveMimeType(fileName || filePath, serverMime);

    if (PREVIEWABLE_MIMES.has(mime)) {
      try {
        await filePreview.openPreview(ctx, { title: fileName || '文件预览', uri: uri, mimeType: mime });
        return true;
      } catch (_e) {}
    }

    const openWithType = async (targetType: string): Promise<boolean> => {
      try {
        await ctx.startAbility({
          action: 'ohos.want.action.viewData',
          uri: uri,
          type: targetType,
          flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION
        });
        return true;
      } catch (_e) {
        return false;
      }
    };

    if (await openWithType(mime)) { return true; }
    if (mime !== '*/*' && await openWithType('*/*')) { return true; }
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
        utd: dataType, uri: uri, title: fileName.length > 0 ? fileName : '下载文件'
      });
      return ShareService.showShare(ctx, data, systemShare.SharePreviewMode.DETAIL);
    } catch (_e) {
      return false;
    }
  }
}

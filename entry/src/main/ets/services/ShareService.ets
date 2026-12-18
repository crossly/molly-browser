import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common, wantConstant } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';

export class ShareService {
  private static showShare(context: common.UIAbilityContext, data: systemShare.SharedData, mode: systemShare.SharePreviewMode): boolean {
    const controller = new systemShare.ShareController(data);
    controller.show(context, { previewMode: mode, selectionMode: systemShare.SelectionMode.SINGLE }).catch(() => {});
    return true;
  }

  public static shareWebPage(ctx: common.UIAbilityContext | undefined, title: string, url: string): boolean {
    if (!ctx || !url || url.trim().length === 0) { return false; }
    try {
      const cleanUrl = url.trim();
      const cleanTitle = title.trim().length > 0 ? title.trim() : cleanUrl;
      const data = new systemShare.SharedData({
        utd: utd.UniformDataType.HYPERLINK,
        content: cleanUrl,
        title: cleanTitle,
        description: cleanUrl
      });
      return ShareService.showShare(ctx, data, systemShare.SharePreviewMode.DEFAULT);
    } catch (_e) {
      return false;
    }
  }

  public static openLocalFile(ctx: common.UIAbilityContext | undefined, filePath: string, mimeType: string): boolean {
    if (!ctx || !filePath || filePath.trim().length === 0) { return false; }
    try {
      if (!fileIo.accessSync(filePath)) { return false; }
      const uri = fileUri.getUriFromPath(filePath);
      ctx.startAbility({
        action: 'ohos.want.action.viewData',
        uri: uri,
        type: mimeType && mimeType.length > 0 ? mimeType : '*/*',
        flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION
      }).catch(() => {});
      return true;
    } catch (_e) {
      return false;
    }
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
        utd: dataType,
        uri: uri,
        title: fileName.length > 0 ? fileName : '下载文件'
      });
      return ShareService.showShare(ctx, data, systemShare.SharePreviewMode.DETAIL);
    } catch (_e) {
      return false;
    }
  }
}

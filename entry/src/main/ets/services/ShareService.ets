import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common, wantConstant } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';

export class ShareService {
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
      const controller = new systemShare.ShareController(data);
      controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE
      }).catch(() => {});
      return true;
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
      let dataType: string = utd.UniformDataType.GENERAL_FILE;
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
      const controller = new systemShare.ShareController(data);
      controller.show(ctx, {
        previewMode: systemShare.SharePreviewMode.DETAIL,
        selectionMode: systemShare.SelectionMode.SINGLE
      }).catch(() => {});
      return true;
    } catch (_e) {
      return false;
    }
  }
}

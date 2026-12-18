import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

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
}

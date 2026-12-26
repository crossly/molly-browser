import {
  MediaAnchorProbe, MediaPlayerAnchor, MediaSniffer, MOLLY_MEDIA_BRIDGE_NAME, SniffedMediaItem
} from '../../../main/ets/engine/MediaSniffer';
import { MediaSniffSheet } from '../../../main/ets/components/MediaSniffSheet';
import { LightweightMediaPlayer } from '../../../main/ets/components/LightweightMediaPlayer';
import { BrowserPalette } from '../../../main/ets/theme/BrowserTheme';
import { I18n, tr, trLang } from '../../../main/ets/theme/I18n';
import { SwitchSettingRow } from '../../../main/ets/components/OverlayPrimitives';

export {
  LightweightMediaPlayer,
  MediaAnchorProbe,
  MediaPlayerAnchor,
  MediaSniffer,
  MediaSniffSheet,
  MOLLY_MEDIA_BRIDGE_NAME,
  SniffedMediaItem
};

export function mediaSnifferText(key: string, count: number = 0, isZh?: boolean): string {
  const zh = isZh !== undefined ? isZh : I18n.isZh();
  if (key === 'overflow_title') { return trLang(zh, '网页媒体嗅探', 'Media sniffer'); }
  if (key === 'overflow_sub') {
    return count > 0
      ? trLang(zh, `已发现 ${count} 个可播放或下载资源`, `${count} playable or downloadable found`)
      : trLang(zh, '查看或重新扫描当前页视频资源', 'View or rescan page media');
  }
  if (key === 'dock_a11y') { return trLang(zh, '嗅探到的媒体', 'Detected media'); }
  if (key === 'toast_enabled') { return tr('已开启网页媒体嗅探，检测到视频时自动提示', 'Media Sniffer enabled'); }
  if (key === 'toast_enabled_reload') { return tr('已开启网页媒体嗅探，可刷新页面以激活全帧嗅探', 'Media Sniffer enabled; reload page for full detection'); }
  if (key === 'toast_disabled') { return tr('已关闭网页媒体嗅探', 'Media Sniffer disabled'); }
  if (key === 'toast_rescan') { return tr('正在重新扫描当前网页媒体...', 'Rescanning page media...'); }
  if (key === 'toast_drm_download') { return tr('该资源受版权保护，无法下载', 'DRM-protected media cannot be downloaded'); }
  if (key === 'toast_drm_play') { return tr('该资源受版权保护，暂不支持内置播放', 'DRM-protected media is not supported'); }
  if (key === 'toast_refresh_source') { return tr('已刷新网页，请点播视频重新获取最新链接', 'Page refreshed. Play the video to refresh the stream URL.'); }
  if (key === 'toast_no_inline') { return tr('页面内未找到可接管的视频组件，已切换全屏播放', 'No inline video found; opening player overlay'); }
  return '';
}

@Component
export struct MediaSnifferSettingRow {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop isOn: boolean = false;
  onToggle: (v: boolean) => void = () => {};

  build() {
    Column() {
      Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 })
      SwitchSettingRow({
        palette: this.palette,
        icon: $r('app.media.ic_video'),
        title: trLang(this.isZh, '网页媒体嗅探', 'Web Media Sniffer'),
        sub: trLang(
          this.isZh,
          '开启后自动识别网页视频与流媒体，直链一键下载、流媒体极简播放；关闭时零注入零开销',
          'Detects webpage videos and streams for playback or direct download; zero overhead when off'
        ),
        isOn: this.isOn,
        onToggle: (v: boolean) => this.onToggle(v)
      })
    }.width('100%')
  }
}

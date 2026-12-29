import { notificationManager } from '@kit.NotificationKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { DownloadRecord, formatBytes, formatSpeed } from './DownloadManager';
import { AppConfig } from '../model/AppConfig';
import { tr } from '../theme/I18n';

export class DownloadNotificationService {
  private static readonly NOTIFICATION_ID: number = 10086;
  private static readonly PROGRESS_INTERVAL_MS: number = 700;
  private static readonly SAME_PCT_INTERVAL_MS: number = 2000;
  private static readonly TERMINAL_MIN_GAP_MS: number = 320;

  private static hostContext: common.UIAbilityContext | undefined = undefined;
  private static permissionAsked: boolean = false;
  private static enabled: boolean = false;
  private static slotReady: boolean = false;
  private static templateChecked: boolean = false;
  private static templateSupported: boolean = false;
  private static cachedAgent: WantAgent | null = null;
  private static lastPublishAt: number = 0;
  private static lastPercent: number = -1;
  private static lastGuid: string = '';
  private static seq: number = 0;

  public static init(ctx: common.UIAbilityContext | undefined): void {
    if (!ctx) { return; }
    DownloadNotificationService.hostContext = ctx;
    try { DownloadNotificationService.enabled = notificationManager.isNotificationEnabledSync(); } catch (_e) {}
  }

  public static detachContext(): void {
    DownloadNotificationService.hostContext = undefined;
    DownloadNotificationService.cachedAgent = null;
  }

  public static onDownloadStarted(rec: DownloadRecord, activeCount: number): void {
    const mySeq = ++DownloadNotificationService.seq;
    const guid = rec.guid; const fileName = rec.fileName; const pct = Math.max(0, Math.min(99, rec.percent));
    const recv = rec.receivedBytes; const total = rec.totalBytes; const speed = rec.speedBytesPerSec;
    DownloadNotificationService.lastPercent = -1;
    DownloadNotificationService.ensurePermissionAndReady(true, () => {
      if (mySeq === DownloadNotificationService.seq) { DownloadNotificationService.publishProgress(mySeq, guid, fileName, pct, recv, total, speed, activeCount, true); }
    });
  }

  public static onDownloadProgress(rec: DownloadRecord, activeCount: number): void {
    if (!DownloadNotificationService.enabled || rec.state !== 'downloading' || rec.percent >= 100) { return; }
    const elapsed = Date.now() - DownloadNotificationService.lastPublishAt;
    const pct = Math.max(0, Math.min(98, rec.percent));
    if (DownloadNotificationService.lastGuid === rec.guid && (elapsed < DownloadNotificationService.PROGRESS_INTERVAL_MS ||
      (pct === DownloadNotificationService.lastPercent && elapsed < DownloadNotificationService.SAME_PCT_INTERVAL_MS))) { return; }
    DownloadNotificationService.publishProgress(++DownloadNotificationService.seq, rec.guid, rec.fileName, pct, rec.receivedBytes, rec.totalBytes, rec.speedBytesPerSec, activeCount, false);
  }

  public static onDownloadCompleted(rec: DownloadRecord, rem: DownloadRecord | null, remCount: number): void {
    const fileName = rec.fileName; const guid = rec.guid;
    const sizeText = formatBytes(rec.totalBytes > 0 ? rec.totalBytes : rec.receivedBytes);
    const doneTitle = tr('下载完成', 'Download complete');
    const doneText = tr(`${fileName}（${sizeText}）`, `${fileName} (${sizeText})`);
    const doneHint = tr('点击查看或打开', 'Tap to view or open');
    DownloadNotificationService.handleStateEnded(rem, remCount, (mySeq: number) => {
      const req = DownloadNotificationService.buildRequest(doneTitle, doneText, doneHint, false, false, true);
      if (DownloadNotificationService.templateSupported) {
        req.template = { name: 'downloadTemplate', data: { title: doneTitle, fileName: doneText, progressValue: 100 } };
      }
      DownloadNotificationService.lastPercent = 100; DownloadNotificationService.lastGuid = guid;
      DownloadNotificationService.publishTerminal(mySeq, req, 0);
    });
  }

  public static onDownloadPaused(rec: DownloadRecord, rem: DownloadRecord | null, remCount: number): void {
    const fileName = rec.fileName;
    const extra = rec.totalBytes > 0 ? tr(`已下载 ${rec.percent}%`, `${rec.percent}% downloaded`) : formatBytes(rec.receivedBytes);
    const pausedTitle = tr('下载已暂停', 'Download paused');
    DownloadNotificationService.handleStateEnded(rem, remCount, (mySeq: number) => {
      DownloadNotificationService.publishTerminal(mySeq, DownloadNotificationService.buildRequest(pausedTitle, fileName, extra, false, true, true), 0);
    });
  }

  public static onDownloadFailed(rec: DownloadRecord, rem: DownloadRecord | null, remCount: number): void {
    const fileName = rec.fileName;
    const failTitle = tr('下载失败', 'Download failed');
    const failHint = tr('点击查看或重试', 'Tap to view or retry');
    DownloadNotificationService.handleStateEnded(rem, remCount, (mySeq: number) => {
      DownloadNotificationService.publishTerminal(mySeq, DownloadNotificationService.buildRequest(failTitle, fileName, failHint, false, false, true), 0);
    });
  }

  public static onDownloadCanceled(rem: DownloadRecord | null, remCount: number): void {
    DownloadNotificationService.handleStateEnded(rem, remCount, () => {
      try { notificationManager.cancel(DownloadNotificationService.NOTIFICATION_ID).catch(() => {}); } catch (_e) {}
    }, true);
  }

  private static handleStateEnded(rem: DownloadRecord | null, remCount: number, onNoActive: (mySeq: number) => void, skipPerm: boolean = false): void {
    const mySeq = ++DownloadNotificationService.seq;
    if (rem !== null && remCount > 0) {
      const g = rem.guid; const n = rem.fileName; const p = Math.max(0, Math.min(98, rem.percent));
      const r = rem.receivedBytes; const t = rem.totalBytes; const s = rem.speedBytesPerSec;
      DownloadNotificationService.ensurePermissionAndReady(false, () => {
        if (mySeq === DownloadNotificationService.seq) { DownloadNotificationService.publishProgress(mySeq, g, n, p, r, t, s, remCount, false); }
      });
      return;
    }
    if (skipPerm) { onNoActive(mySeq); return; }
    DownloadNotificationService.ensurePermissionAndReady(false, () => { if (mySeq === DownloadNotificationService.seq) { onNoActive(mySeq); } });
  }

  private static buildRequest(title: string, text: string, additionalText: string, isOngoing: boolean, isAlertOnce: boolean, tapDismissed: boolean): notificationManager.NotificationRequest {
    return {
      id: DownloadNotificationService.NOTIFICATION_ID, notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing, isAlertOnce, tapDismissed,
      content: { notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT, normal: { title, text, additionalText } }
    };
  }

  private static ensurePermissionAndReady(canPrompt: boolean, onReady: () => void): void {
    try {
      if (notificationManager.isNotificationEnabledSync()) { DownloadNotificationService.enabled = true; DownloadNotificationService.prepareMetaAndRun(onReady); return; }
    } catch (_e) {}
    if (!canPrompt || DownloadNotificationService.permissionAsked || !DownloadNotificationService.hostContext) { return; }
    DownloadNotificationService.permissionAsked = true;
    try {
      notificationManager.requestEnableNotification(DownloadNotificationService.hostContext).then(() => {
        DownloadNotificationService.enabled = true; DownloadNotificationService.prepareMetaAndRun(onReady);
      }).catch(() => { DownloadNotificationService.enabled = false; });
    } catch (_e) {}
  }

  private static prepareMetaAndRun(onReady: () => void): void {
    const afterSlot = (): void => {
      if (DownloadNotificationService.templateChecked) { onReady(); return; }
      DownloadNotificationService.templateChecked = true;
      try {
        notificationManager.isSupportTemplate('downloadTemplate')
          .then((ok: boolean) => { DownloadNotificationService.templateSupported = ok; onReady(); })
          .catch(() => { DownloadNotificationService.templateSupported = false; onReady(); });
      } catch (_e) { DownloadNotificationService.templateSupported = false; onReady(); }
    };
    if (DownloadNotificationService.slotReady) { afterSlot(); return; }
    DownloadNotificationService.slotReady = true;
    try { notificationManager.addSlot(notificationManager.SlotType.SERVICE_INFORMATION).then(afterSlot).catch(afterSlot); } catch (_e) { afterSlot(); }
  }

  private static publishProgress(mySeq: number, guid: string, fileName: string, pct: number, recv: number, total: number, speedBps: number, activeCount: number, isInitial: boolean): void {
    if (mySeq !== DownloadNotificationService.seq) { return; }
    const title = activeCount > 1
      ? tr(`正在下载 ${activeCount} 个文件`, `Downloading ${activeCount} files`)
      : tr('正在下载', 'Downloading');
    const speed = speedBps > 0 ? ` · ${formatSpeed(speedBps)}` : '';
    const extra = total > 0 ? `${pct}%${speed}` : `${formatBytes(recv)}${speed}`;
    const req = DownloadNotificationService.buildRequest(title, fileName, extra, true, !isInitial, false);
    if (DownloadNotificationService.templateSupported) {
      req.template = { name: 'downloadTemplate', data: { title, fileName: `${fileName} (${extra})`, progressValue: pct } };
    }
    DownloadNotificationService.lastPercent = pct; DownloadNotificationService.lastGuid = guid;
    DownloadNotificationService.publishWithAgent(mySeq, req, false, 0);
  }

  private static publishTerminal(mySeq: number, req: notificationManager.NotificationRequest, attempt: number): void {
    if (mySeq !== DownloadNotificationService.seq) { return; }
    const elapsed = Date.now() - DownloadNotificationService.lastPublishAt;
    const waitMs = attempt === 0 && elapsed < DownloadNotificationService.TERMINAL_MIN_GAP_MS ? (DownloadNotificationService.TERMINAL_MIN_GAP_MS - elapsed) : 0;
    if (waitMs > 0) { setTimeout(() => DownloadNotificationService.publishWithAgent(mySeq, req, true, attempt), waitMs); }
    else { DownloadNotificationService.publishWithAgent(mySeq, req, true, attempt); }
  }

  private static publishWithAgent(mySeq: number, req: notificationManager.NotificationRequest, retryOnFail: boolean, attempt: number): void {
    const doPublish = (agent: WantAgent | null): void => {
      if (mySeq !== DownloadNotificationService.seq) { return; }
      if (agent !== null) { req.wantAgent = agent; }
      DownloadNotificationService.lastPublishAt = Date.now();
      try {
        notificationManager.publish(req).catch(() => {
          if (retryOnFail && attempt < 3 && mySeq === DownloadNotificationService.seq) {
            setTimeout(() => DownloadNotificationService.publishWithAgent(mySeq, req, true, attempt + 1), (attempt + 1) * 450);
          }
        });
      } catch (_e) {}
    };
    if (DownloadNotificationService.cachedAgent !== null) { doPublish(DownloadNotificationService.cachedAgent); return; }
    const bundleName = DownloadNotificationService.hostContext?.abilityInfo?.bundleName || AppConfig.BUNDLE_NAME;
    const abilityName = DownloadNotificationService.hostContext?.abilityInfo?.name || 'EntryAbility';
    try {
      wantAgent.getWantAgent({
        wants: [{ bundleName, abilityName, parameters: { mollyAction: 'open_downloads' } }],
        actionType: wantAgent.OperationType.START_ABILITY, requestCode: DownloadNotificationService.NOTIFICATION_ID,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      }).then((agent: WantAgent) => { DownloadNotificationService.cachedAgent = agent; doPublish(agent); }).catch(() => doPublish(null));
    } catch (_e) { doPublish(null); }
  }
}

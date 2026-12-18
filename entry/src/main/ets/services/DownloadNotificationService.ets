import { notificationManager } from '@kit.NotificationKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { DownloadRecord, formatBytes, formatSpeed } from './DownloadManager';

// Single reusable notification for Molly downloads (progress -> completion in-place on ID 10086).
// Uses a monotonic sequence number + immutable snapshots + anti-1600009 spacing/retry
// so fast downloads never let a stale progress frame overwrite completion or get rate-limited.
export class DownloadNotificationService {
  private static readonly NOTIFICATION_ID: number = 10086;
  private static readonly PROGRESS_INTERVAL_MS: number = 700;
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
    try {
      DownloadNotificationService.enabled = notificationManager.isNotificationEnabledSync();
    } catch (_e) {}
  }

  public static onDownloadStarted(rec: DownloadRecord, activeCount: number): void {
    const mySeq = ++DownloadNotificationService.seq;
    const fileName = rec.fileName;
    const guid = rec.guid;
    const pct = Math.max(0, Math.min(99, rec.percent));
    const total = rec.totalBytes;
    const recv = rec.receivedBytes;
    const speed = rec.speedBytesPerSec;
    DownloadNotificationService.lastPercent = -1;
    DownloadNotificationService.ensurePermissionAndReady(true, () => {
      if (mySeq !== DownloadNotificationService.seq) { return; }
      DownloadNotificationService.publishProgress(mySeq, guid, fileName, pct, recv, total, speed, activeCount, true);
    });
  }

  public static onDownloadProgress(rec: DownloadRecord, activeCount: number): void {
    if (!DownloadNotificationService.enabled || rec.state !== 'downloading' || rec.percent >= 100) { return; }
    const now = Date.now();
    const sameTask = DownloadNotificationService.lastGuid === rec.guid;
    if (sameTask && now - DownloadNotificationService.lastPublishAt < DownloadNotificationService.PROGRESS_INTERVAL_MS) {
      return;
    }
    const mySeq = ++DownloadNotificationService.seq;
    const pct = Math.max(0, Math.min(98, rec.percent));
    DownloadNotificationService.publishProgress(
      mySeq, rec.guid, rec.fileName, pct, rec.receivedBytes, rec.totalBytes, rec.speedBytesPerSec, activeCount, false
    );
  }

  public static onDownloadCompleted(rec: DownloadRecord, remainingActive: DownloadRecord | null, remainingCount: number): void {
    const mySeq = ++DownloadNotificationService.seq;
    if (remainingActive !== null && remainingCount > 0) {
      const remGuid = remainingActive.guid;
      const remName = remainingActive.fileName;
      const remPct = Math.max(0, Math.min(98, remainingActive.percent));
      const remRecv = remainingActive.receivedBytes;
      const remTotal = remainingActive.totalBytes;
      const remSpeed = remainingActive.speedBytesPerSec;
      DownloadNotificationService.ensurePermissionAndReady(false, () => {
        if (mySeq !== DownloadNotificationService.seq) { return; }
        DownloadNotificationService.publishProgress(mySeq, remGuid, remName, remPct, remRecv, remTotal, remSpeed, remainingCount, false);
      });
      return;
    }

    const fileName = rec.fileName;
    const guid = rec.guid;
    const sizeText = formatBytes(rec.totalBytes > 0 ? rec.totalBytes : rec.receivedBytes);
    DownloadNotificationService.ensurePermissionAndReady(false, () => {
      if (mySeq !== DownloadNotificationService.seq) { return; }
      const req: notificationManager.NotificationRequest = {
        id: DownloadNotificationService.NOTIFICATION_ID,
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        isOngoing: false,
        isAlertOnce: false,
        tapDismissed: true,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '下载完成',
            text: `${fileName}（${sizeText}）`,
            additionalText: '点击查看或打开'
          }
        }
      };
      if (DownloadNotificationService.templateSupported) {
        req.template = {
          name: 'downloadTemplate',
          data: { title: '下载完成', fileName: `${fileName}（${sizeText}）`, progressValue: 100 }
        };
      }
      DownloadNotificationService.lastPercent = 100;
      DownloadNotificationService.lastGuid = guid;
      DownloadNotificationService.publishTerminal(mySeq, req, 0);
    });
  }

  public static onDownloadPaused(rec: DownloadRecord, remainingActive: DownloadRecord | null, remainingCount: number): void {
    const mySeq = ++DownloadNotificationService.seq;
    if (remainingActive !== null && remainingCount > 0) {
      const rem = remainingActive;
      DownloadNotificationService.ensurePermissionAndReady(false, () => {
        if (mySeq !== DownloadNotificationService.seq) { return; }
        DownloadNotificationService.publishProgress(mySeq, rem.guid, rem.fileName, Math.min(98, rem.percent), rem.receivedBytes, rem.totalBytes, rem.speedBytesPerSec, remainingCount, false);
      });
      return;
    }
    const fileName = rec.fileName;
    const extra = rec.totalBytes > 0 ? `已下载 ${rec.percent}%` : formatBytes(rec.receivedBytes);
    DownloadNotificationService.ensurePermissionAndReady(false, () => {
      if (mySeq !== DownloadNotificationService.seq) { return; }
      DownloadNotificationService.publishTerminal(mySeq, {
        id: DownloadNotificationService.NOTIFICATION_ID,
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        isOngoing: false,
        isAlertOnce: true,
        tapDismissed: true,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: { title: '下载已暂停', text: fileName, additionalText: extra }
        }
      }, 0);
    });
  }

  public static onDownloadFailed(rec: DownloadRecord, remainingActive: DownloadRecord | null, remainingCount: number): void {
    const mySeq = ++DownloadNotificationService.seq;
    if (remainingActive !== null && remainingCount > 0) {
      const rem = remainingActive;
      DownloadNotificationService.ensurePermissionAndReady(false, () => {
        if (mySeq !== DownloadNotificationService.seq) { return; }
        DownloadNotificationService.publishProgress(mySeq, rem.guid, rem.fileName, Math.min(98, rem.percent), rem.receivedBytes, rem.totalBytes, rem.speedBytesPerSec, remainingCount, false);
      });
      return;
    }
    const fileName = rec.fileName;
    DownloadNotificationService.ensurePermissionAndReady(false, () => {
      if (mySeq !== DownloadNotificationService.seq) { return; }
      DownloadNotificationService.publishTerminal(mySeq, {
        id: DownloadNotificationService.NOTIFICATION_ID,
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        isOngoing: false,
        isAlertOnce: false,
        tapDismissed: true,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: { title: '下载失败', text: fileName, additionalText: '点击查看或重试' }
        }
      }, 0);
    });
  }

  public static onDownloadCanceled(remainingActive: DownloadRecord | null, remainingCount: number): void {
    const mySeq = ++DownloadNotificationService.seq;
    if (remainingActive !== null && remainingCount > 0) {
      const rem = remainingActive;
      DownloadNotificationService.ensurePermissionAndReady(false, () => {
        if (mySeq !== DownloadNotificationService.seq) { return; }
        DownloadNotificationService.publishProgress(mySeq, rem.guid, rem.fileName, Math.min(98, rem.percent), rem.receivedBytes, rem.totalBytes, rem.speedBytesPerSec, remainingCount, false);
      });
      return;
    }
    try { notificationManager.cancel(DownloadNotificationService.NOTIFICATION_ID).catch(() => {}); } catch (_e) {}
  }

  private static ensurePermissionAndReady(canPrompt: boolean, onReady: () => void): void {
    try {
      if (notificationManager.isNotificationEnabledSync()) {
        DownloadNotificationService.enabled = true;
        DownloadNotificationService.prepareMetaAndRun(onReady);
        return;
      }
    } catch (_e) {}

    if (!canPrompt || DownloadNotificationService.permissionAsked || !DownloadNotificationService.hostContext) { return; }
    DownloadNotificationService.permissionAsked = true;
    try {
      notificationManager.requestEnableNotification(DownloadNotificationService.hostContext).then(() => {
        DownloadNotificationService.enabled = true;
        DownloadNotificationService.prepareMetaAndRun(onReady);
      }).catch(() => {
        DownloadNotificationService.enabled = false;
      });
    } catch (_e) {}
  }

  private static prepareMetaAndRun(onReady: () => void): void {
    const afterSlot = (): void => {
      if (DownloadNotificationService.templateChecked) {
        onReady();
        return;
      }
      DownloadNotificationService.templateChecked = true;
      try {
        notificationManager.isSupportTemplate('downloadTemplate').then((ok: boolean) => {
          DownloadNotificationService.templateSupported = ok;
          onReady();
        }).catch(() => {
          DownloadNotificationService.templateSupported = false;
          onReady();
        });
      } catch (_e) {
        DownloadNotificationService.templateSupported = false;
        onReady();
      }
    };

    if (DownloadNotificationService.slotReady) {
      afterSlot();
      return;
    }
    DownloadNotificationService.slotReady = true;
    try {
      notificationManager.addSlot(notificationManager.SlotType.SERVICE_INFORMATION).then(() => afterSlot()).catch(() => afterSlot());
    } catch (_e) {
      afterSlot();
    }
  }

  private static publishProgress(
    mySeq: number, guid: string, fileName: string, pct: number,
    receivedBytes: number, totalBytes: number, speedBytesPerSec: number,
    activeCount: number, isInitial: boolean
  ): void {
    if (mySeq !== DownloadNotificationService.seq) { return; }
    const title = activeCount > 1 ? `正在下载 ${activeCount} 个文件` : '正在下载';
    const speed = speedBytesPerSec > 0 ? ` · ${formatSpeed(speedBytesPerSec)}` : '';
    const extra = totalBytes > 0 ? `${pct}%${speed}` : `${formatBytes(receivedBytes)}${speed}`;

    const req: notificationManager.NotificationRequest = {
      id: DownloadNotificationService.NOTIFICATION_ID,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: true,
      isAlertOnce: !isInitial,
      tapDismissed: false,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: title, text: fileName, additionalText: extra }
      }
    };
    if (DownloadNotificationService.templateSupported) {
      req.template = {
        name: 'downloadTemplate',
        data: { title: title, fileName: `${fileName} (${extra})`, progressValue: pct }
      };
    }

    DownloadNotificationService.lastPercent = pct;
    DownloadNotificationService.lastGuid = guid;
    DownloadNotificationService.publishWithAgent(mySeq, req, false, 0);
  }

  private static publishTerminal(mySeq: number, req: notificationManager.NotificationRequest, attempt: number): void {
    if (mySeq !== DownloadNotificationService.seq) { return; }
    const elapsed = Date.now() - DownloadNotificationService.lastPublishAt;
    const waitMs = attempt === 0 && elapsed < DownloadNotificationService.TERMINAL_MIN_GAP_MS
      ? (DownloadNotificationService.TERMINAL_MIN_GAP_MS - elapsed)
      : 0;
    if (waitMs > 0) {
      setTimeout(() => DownloadNotificationService.publishWithAgent(mySeq, req, true, attempt), waitMs);
    } else {
      DownloadNotificationService.publishWithAgent(mySeq, req, true, attempt);
    }
  }

  private static publishWithAgent(
    mySeq: number, req: notificationManager.NotificationRequest, retryOnFail: boolean, attempt: number
  ): void {
    const doPublish = (agent: WantAgent | null): void => {
      if (mySeq !== DownloadNotificationService.seq) { return; }
      if (agent !== null) { req.wantAgent = agent; }
      DownloadNotificationService.lastPublishAt = Date.now();
      try {
        notificationManager.publish(req).catch(() => {
          if (retryOnFail && attempt < 3 && mySeq === DownloadNotificationService.seq) {
            const backoff = (attempt + 1) * 450;
            setTimeout(() => DownloadNotificationService.publishWithAgent(mySeq, req, true, attempt + 1), backoff);
          }
        });
      } catch (_e) {}
    };

    if (DownloadNotificationService.cachedAgent !== null) {
      doPublish(DownloadNotificationService.cachedAgent);
      return;
    }
    const bundleName = DownloadNotificationService.hostContext?.abilityInfo?.bundleName || 'dev.ricky.molly';
    const abilityName = DownloadNotificationService.hostContext?.abilityInfo?.name || 'EntryAbility';
    try {
      wantAgent.getWantAgent({
        wants: [{ bundleName: bundleName, abilityName: abilityName, parameters: { mollyAction: 'open_downloads' } }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: DownloadNotificationService.NOTIFICATION_ID,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      }).then((agent: WantAgent) => {
        DownloadNotificationService.cachedAgent = agent;
        doPublish(agent);
      }).catch(() => doPublish(null));
    } catch (_e) {
      doPublish(null);
    }
  }
}

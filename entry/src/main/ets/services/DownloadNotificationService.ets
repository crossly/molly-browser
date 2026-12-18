import { notificationManager } from '@kit.NotificationKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { DownloadRecord, formatBytes, formatSpeed } from './DownloadManager';

// Single reusable notification for Molly downloads (progress -> completion in-place on ID 10086).
export class DownloadNotificationService {
  private static readonly NOTIFICATION_ID: number = 10086;
  private static readonly UPDATE_INTERVAL_MS: number = 650;
  private static readonly MIN_PERCENT_STEP: number = 4;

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

  public static init(ctx: common.UIAbilityContext | undefined): void {
    if (!ctx) { return; }
    DownloadNotificationService.hostContext = ctx;
    try {
      DownloadNotificationService.enabled = notificationManager.isNotificationEnabledSync();
    } catch (_e) {}
  }

  public static onDownloadStarted(rec: DownloadRecord, activeCount: number): void {
    DownloadNotificationService.lastPublishAt = 0;
    DownloadNotificationService.lastPercent = -1;
    DownloadNotificationService.ensurePermissionAndPublish(() => {
      DownloadNotificationService.publishProgress(rec, activeCount, true);
    });
  }

  public static onDownloadProgress(rec: DownloadRecord, activeCount: number): void {
    if (!DownloadNotificationService.enabled) { return; }
    const now = Date.now();
    const sameTask = DownloadNotificationService.lastGuid === rec.guid;
    const pctDelta = Math.abs(rec.percent - DownloadNotificationService.lastPercent);
    if (sameTask && now - DownloadNotificationService.lastPublishAt < DownloadNotificationService.UPDATE_INTERVAL_MS && pctDelta < DownloadNotificationService.MIN_PERCENT_STEP) {
      return;
    }
    DownloadNotificationService.publishProgress(rec, activeCount, false);
  }

  public static onDownloadCompleted(rec: DownloadRecord, remainingActive: DownloadRecord | null, remainingCount: number): void {
    if (!DownloadNotificationService.enabled) { return; }
    if (remainingActive !== null && remainingCount > 0) {
      DownloadNotificationService.publishProgress(remainingActive, remainingCount, true);
      return;
    }
    const sizeText = formatBytes(rec.totalBytes > 0 ? rec.totalBytes : rec.receivedBytes);
    DownloadNotificationService.publishSingle({
      id: DownloadNotificationService.NOTIFICATION_ID,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: false,
      isAlertOnce: false,
      tapDismissed: true,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: '下载完成',
          text: `${rec.fileName}（${sizeText}）`,
          additionalText: '点击查看或打开'
        }
      }
    });
    DownloadNotificationService.lastPercent = 100;
    DownloadNotificationService.lastGuid = rec.guid;
  }

  public static onDownloadPaused(rec: DownloadRecord, remainingActive: DownloadRecord | null, remainingCount: number): void {
    if (!DownloadNotificationService.enabled) { return; }
    if (remainingActive !== null && remainingCount > 0) {
      DownloadNotificationService.publishProgress(remainingActive, remainingCount, true);
      return;
    }
    DownloadNotificationService.publishSingle({
      id: DownloadNotificationService.NOTIFICATION_ID,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: false,
      isAlertOnce: true,
      tapDismissed: true,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: '下载已暂停',
          text: rec.fileName,
          additionalText: rec.totalBytes > 0 ? `已下载 ${rec.percent}%` : formatBytes(rec.receivedBytes)
        }
      }
    });
  }

  public static onDownloadFailed(rec: DownloadRecord, remainingActive: DownloadRecord | null, remainingCount: number): void {
    if (!DownloadNotificationService.enabled) { return; }
    if (remainingActive !== null && remainingCount > 0) {
      DownloadNotificationService.publishProgress(remainingActive, remainingCount, true);
      return;
    }
    DownloadNotificationService.publishSingle({
      id: DownloadNotificationService.NOTIFICATION_ID,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: false,
      isAlertOnce: false,
      tapDismissed: true,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: '下载失败',
          text: rec.fileName,
          additionalText: '点击查看或重试'
        }
      }
    });
  }

  public static onDownloadCanceled(remainingActive: DownloadRecord | null, remainingCount: number): void {
    if (remainingActive !== null && remainingCount > 0) {
      if (DownloadNotificationService.enabled) {
        DownloadNotificationService.publishProgress(remainingActive, remainingCount, true);
      }
      return;
    }
    try { notificationManager.cancel(DownloadNotificationService.NOTIFICATION_ID).catch(() => {}); } catch (_e) {}
  }

  private static ensurePermissionAndPublish(onReady: () => void): void {
    try {
      const currentlyEnabled = notificationManager.isNotificationEnabledSync();
      if (currentlyEnabled) {
        DownloadNotificationService.enabled = true;
        DownloadNotificationService.prepareMetaAndRun(onReady);
        return;
      }
    } catch (_e) {}

    if (DownloadNotificationService.permissionAsked || !DownloadNotificationService.hostContext) { return; }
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

  private static publishProgress(rec: DownloadRecord, activeCount: number, isInitial: boolean): void {
    const pct = Math.max(0, Math.min(99, rec.percent));
    const title = activeCount > 1 ? `正在下载 ${activeCount} 个文件` : '正在下载';
    const speed = rec.speedBytesPerSec > 0 ? ` · ${formatSpeed(rec.speedBytesPerSec)}` : '';
    const extra = rec.totalBytes > 0 ? `${pct}%${speed}` : `${formatBytes(rec.receivedBytes)}${speed}`;

    const req: notificationManager.NotificationRequest = {
      id: DownloadNotificationService.NOTIFICATION_ID,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: true,
      isAlertOnce: !isInitial,
      tapDismissed: false,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: title, text: rec.fileName, additionalText: extra }
      }
    };
    if (DownloadNotificationService.templateSupported) {
      req.template = {
        name: 'downloadTemplate',
        data: { title: title, fileName: `${rec.fileName} (${extra})`, progressValue: pct }
      };
    }

    DownloadNotificationService.lastPublishAt = Date.now();
    DownloadNotificationService.lastPercent = pct;
    DownloadNotificationService.lastGuid = rec.guid;
    DownloadNotificationService.publishSingle(req);
  }

  private static publishSingle(req: notificationManager.NotificationRequest): void {
    const doPublish = (agent: WantAgent | null): void => {
      if (agent !== null) { req.wantAgent = agent; }
      try { notificationManager.publish(req).catch(() => {}); } catch (_e) {}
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

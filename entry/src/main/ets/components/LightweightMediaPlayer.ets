import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { MediaSniffer, MediaPlayerAnchor, SniffedMediaItem } from '../engine/MediaSniffer';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import { BrowserPalette, fireHaptic, HAPTIC_TICK, MOTION_MICRO, MOTION_SHEET, MOTION_STANDARD, resolveMotionDuration } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';

interface SpeedPreset {
  label: string;
  speed: media.PlaybackSpeed;
}

const SPEED_PRESETS: SpeedPreset[] = [
  { label: '0.75x', speed: media.PlaybackSpeed.SPEED_FORWARD_0_75_X },
  { label: '1.0x', speed: media.PlaybackSpeed.SPEED_FORWARD_1_00_X },
  { label: '1.25x', speed: media.PlaybackSpeed.SPEED_FORWARD_1_25_X },
  { label: '1.5x', speed: media.PlaybackSpeed.SPEED_FORWARD_1_50_X },
  { label: '2.0x', speed: media.PlaybackSpeed.SPEED_FORWARD_2_00_X }
];

const MINI_WIDTH_VP: number = 224;
const MINI_EDGE_GAP_VP: number = 12;
const PREPARE_TIMEOUT_MS: number = 15000;

@Component
export struct LightweightMediaPlayer {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('appInForeground') @Watch('onAppForegroundChanged') appInForeground: boolean = true;
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  // headerCandidates MUST be declared before mediaItem so @Watch('onMediaSourceChanged') reads fresh headers
  @Prop headerCandidates: Array<Record<string, string>> = [];
  @Prop @Watch('onMediaSourceChanged') mediaItem: SniffedMediaItem;
  @Prop @Watch('onLayoutChanged') layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop reducedMotion: boolean = false;
  @Prop anchorRect: MediaPlayerAnchor | null = null;

  onClose: () => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onDownload: (item: SniffedMediaItem) => void = () => {};
  onRefreshSource: () => void = () => {};
  onFullscreenChange: (isFullscreen: boolean, preferLandscape: boolean) => void = () => {};
  onMiniModeChange: (isMini: boolean) => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};

  @State isMiniMode: boolean = false;
  @State isFullscreen: boolean = false;
  @State isPlaying: boolean = false;
  @State isBuffering: boolean = true;
  @State isCompleted: boolean = false;
  @State isMuted: boolean = false;
  @State showControls: boolean = true;
  @State speedIndex: number = 1;
  @State currentTimeMs: number = 0;
  @State durationMs: number = 0;
  @State isSeeking: boolean = false;
  @State seekPreviewMs: number = 0;
  @State videoRatio: number = 16 / 9;
  @State hasVideoTrack: boolean = true;
  @State errorMessage: string = '';

  @State miniX: number = 12;
  @State miniY: number = 96;
  @State isDraggingMini: boolean = false;

  private xcController: XComponentController = new XComponentController();
  private avPlayer: media.AVPlayer | null = null;
  private surfaceId: string = '';
  private playerState: string = 'idle';
  private pendingPrepare: boolean = false;
  private pausedByAudioInterrupt: boolean = false;
  private lastPreferLandscape: boolean = false;
  private disposed: boolean = false;
  private loadEpoch: number = 0;
  private headerAttemptIdx: number = 0;
  private hudTimerId: number = -1;
  private errorTimerId: number = -1;
  private prepareTimeoutId: number = -1;
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private lastDragEndMs: number = 0;
  private lastTimeReportMs: number = -1;

  aboutToAppear(): void {
    this.disposed = false;
    this.hasVideoTrack = this.mediaItem.kind !== 'audio';
    if (this.mediaItem.width > 0 && this.mediaItem.height > 0) {
      this.videoRatio = this.clampRatio(this.mediaItem.width / this.mediaItem.height);
    }
    this.placeMiniDefault();
    this.onMiniModeChange(false);
    this.onRegisterBack(() => this.handleBackPress());
    this.scheduleHudAutoHide();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.clearHudTimer();
    this.clearErrorTimer();
    this.clearPrepareTimer();
    this.onRegisterBack(undefined);
    if (this.isFullscreen) {
      this.isFullscreen = false;
      this.lastPreferLandscape = false;
      this.onFullscreenChange(false, false);
    }
    this.onMiniModeChange(false);
    this.releasePlayer();
  }

  private onAppForegroundChanged(): void {
    if (!this.appInForeground && this.isPlaying && this.avPlayer !== null) {
      try { this.avPlayer.pause().catch(() => {}); } catch (_e) {}
    }
  }

  private handleBackPress(): boolean {
    if (this.isMiniMode) { return false; }
    if (this.isFullscreen) {
      this.toggleFullscreen();
      return true;
    }
    this.onClose();
    return true;
  }

  private onLayoutChanged(): void {
    if (this.isMiniMode) {
      this.snapMiniToNearestEdge(this.miniX, this.miniY, false);
    } else {
      this.placeMiniDefault();
    }
  }

  private onMediaSourceChanged(): void {
    if (this.disposed) { return; }
    this.errorMessage = '';
    this.isBuffering = true;
    this.isCompleted = false;
    this.isPlaying = false;
    this.currentTimeMs = 0;
    this.durationMs = 0;
    this.lastTimeReportMs = -1;
    this.headerAttemptIdx = 0;
    this.hasVideoTrack = this.mediaItem.kind !== 'audio';
    if (this.mediaItem.width > 0 && this.mediaItem.height > 0) {
      this.videoRatio = this.clampRatio(this.mediaItem.width / this.mediaItem.height);
    } else {
      this.videoRatio = 16 / 9;
    }
    this.showControls = true;
    this.scheduleHudAutoHide();
    if (this.surfaceId.length > 0) {
      this.startPlayback();
    }
  }

  private runAnimated(durationMs: number, mutator: () => void): void {
    const dur = resolveMotionDuration(durationMs, this.reducedMotion);
    if (dur <= 0) {
      mutator();
      return;
    }
    try {
      this.getUIContext().animateTo({ duration: dur, curve: Curve.FastOutSlowIn }, mutator);
    } catch (_e) {
      mutator();
    }
  }

  private clampRatio(raw: number): number {
    if (!Number.isFinite(raw) || raw <= 0) { return 16 / 9; }
    return Math.max(0.56, Math.min(2.39, raw));
  }

  private anchoredBox(): boolean { return this.anchorRect !== null && !this.isMiniMode && !this.isFullscreen; }
  private hudTopPad(): number { return this.anchoredBox() ? 8 : Math.max(14, this.windowSafeInsets.safeTop + 8); }
  private hudBottomPad(): number { return this.anchoredBox() ? 8 : Math.max(14, this.isFullscreen ? 14 : this.windowSafeInsets.safeBottom + 12); }
  private hudLeftPad(): number { return this.anchoredBox() ? 10 : Math.max(14, this.windowSafeInsets.safeLeft + 10); }
  private hudRightPad(): number { return this.anchoredBox() ? 10 : Math.max(14, this.windowSafeInsets.safeRight + 10); }

  private miniHeight(): number {
    if (!this.hasVideoTrack) { return 76; }
    return Math.max(108, Math.min(168, Math.round(MINI_WIDTH_VP / this.videoRatio)));
  }

  private placeMiniDefault(): void {
    const rightX = Math.max(MINI_EDGE_GAP_VP + this.windowSafeInsets.safeLeft, this.layout.widthVp - MINI_WIDTH_VP - MINI_EDGE_GAP_VP - this.windowSafeInsets.safeRight);
    const topY = Math.max(72, this.windowSafeInsets.safeTop + 56);
    this.miniX = rightX;
    this.miniY = topY;
  }

  private snapMiniToNearestEdge(rawX: number, rawY: number, animated: boolean = true): void {
    const minX = MINI_EDGE_GAP_VP + this.windowSafeInsets.safeLeft;
    const maxX = Math.max(minX, this.layout.widthVp - MINI_WIDTH_VP - MINI_EDGE_GAP_VP - this.windowSafeInsets.safeRight);
    const minY = this.windowSafeInsets.safeTop + 12;
    const maxY = Math.max(minY, this.layout.heightVp - this.miniHeight() - this.windowSafeInsets.safeBottom - 84);
    const midX = (minX + maxX) / 2;
    const targetX = rawX < midX ? minX : maxX;
    const targetY = Math.max(minY, Math.min(maxY, rawY));
    if (animated) {
      this.runAnimated(MOTION_SHEET, () => {
        this.miniX = targetX;
        this.miniY = targetY;
      });
    } else {
      this.miniX = targetX;
      this.miniY = targetY;
    }
  }

  private clearHudTimer(): void {
    if (this.hudTimerId !== -1) {
      clearTimeout(this.hudTimerId);
      this.hudTimerId = -1;
    }
  }

  private clearErrorTimer(): void {
    if (this.errorTimerId !== -1) {
      clearTimeout(this.errorTimerId);
      this.errorTimerId = -1;
    }
  }

  private clearPrepareTimer(): void {
    if (this.prepareTimeoutId !== -1) {
      clearTimeout(this.prepareTimeoutId);
      this.prepareTimeoutId = -1;
    }
  }

  private startPrepareTimer(epoch: number): void {
    this.clearPrepareTimer();
    this.prepareTimeoutId = setTimeout(() => {
      this.prepareTimeoutId = -1;
      if (this.disposed || epoch !== this.loadEpoch || this.isPlaying || this.currentTimeMs > 0) { return; }
      if (this.playerState === 'prepared' || this.playerState === 'playing' || this.playerState === 'paused' || this.playerState === 'completed') {
        return;
      }
      if (!this.tryFallbackHeaderStrategy(epoch)) {
        this.scheduleTerminalError(epoch);
      }
    }, PREPARE_TIMEOUT_MS);
  }

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private scheduleTerminalError(epoch: number): void {
    this.clearPrepareTimer();
    this.clearErrorTimer();
    this.errorTimerId = setTimeout(() => {
      this.errorTimerId = -1;
      if (this.disposed || epoch !== this.loadEpoch || this.isPlaying || this.currentTimeMs > 0) { return; }
      if (this.playerState === 'playing' || this.playerState === 'prepared' || this.playerState === 'paused') { return; }
      this.isPlaying = false;
      this.isBuffering = false;
      this.showControls = true;
      this.errorMessage = this.mediaItem.kind === 'dash'
        ? this.t('该 DASH 流格式暂不被系统原生解码支持，可复制链接使用外部播放器', 'This DASH stream is not supported by native decoding. Copy the URL to use an external player.')
        : this.t('无法播放此流媒体，可能存在加密限制或链接已过期', 'Unable to play this stream. It may be protected or the link may have expired.');
    }, 550);
  }

  private scheduleHudAutoHide(): void {
    this.clearHudTimer();
    if (!this.showControls || this.isSeeking || this.errorMessage.length > 0 || !this.isPlaying) { return; }
    this.hudTimerId = setTimeout(() => {
      this.hudTimerId = -1;
      if (!this.disposed && this.isPlaying && !this.isSeeking && this.errorMessage.length === 0) {
        this.showControls = false;
      }
    }, 4000);
  }

  private toggleHud(): void {
    this.showControls = !this.showControls;
    if (this.showControls) { this.scheduleHudAutoHide(); }
    else { this.clearHudTimer(); }
  }

  private releasePlayer(): void {
    this.clearPrepareTimer();
    this.pendingPrepare = false;
    this.pausedByAudioInterrupt = false;
    const p = this.avPlayer;
    this.avPlayer = null;
    this.playerState = 'released';
    if (p === null) { return; }
    try {
      p.off('stateChange');
      p.off('timeUpdate');
      p.off('durationUpdate');
      p.off('videoSizeChange');
      p.off('bufferingUpdate');
      p.off('audioInterrupt');
      p.off('error');
      p.release().catch(() => {});
    } catch (_e) {}
  }

  private bindSurfaceAndPrepare(player: media.AVPlayer, epoch: number): void {
    if (this.disposed || epoch !== this.loadEpoch || this.avPlayer !== player) { return; }
    this.pendingPrepare = false;
    try {
      player.surfaceId = this.surfaceId;
    } catch (_e) {}
    this.startPrepareTimer(epoch);
    player.prepare().catch(() => {
      if (!this.disposed && epoch === this.loadEpoch && this.avPlayer === player) {
        if (!this.tryFallbackHeaderStrategy(epoch)) {
          this.scheduleTerminalError(epoch);
        }
      }
    });
  }

  private startPlayback(resetAttempt: boolean = true): void {
    if (resetAttempt) { this.headerAttemptIdx = 0; }
    this.clearErrorTimer();
    this.clearPrepareTimer();
    const epoch = ++this.loadEpoch;
    this.errorMessage = '';
    this.isBuffering = true;
    this.isCompleted = false;
    this.releasePlayer();
    media.createAVPlayer().then((player: media.AVPlayer) => {
      if (this.disposed || epoch !== this.loadEpoch) {
        try { player.release().catch(() => {}); } catch (_e) {}
        return;
      }
      this.avPlayer = player;
      this.playerState = 'idle';
      this.bindPlayerEvents(player, epoch);
      this.attachSource(player, epoch);
    }).catch(() => {
      if (!this.disposed && epoch === this.loadEpoch) {
        this.scheduleTerminalError(epoch);
      }
    });
  }

  private tryFallbackHeaderStrategy(epoch: number): boolean {
    if (this.disposed || epoch !== this.loadEpoch || this.currentTimeMs > 0) { return false; }
    // Allow iterating all headerCandidates plus one final bare player.url attempt
    if (this.headerAttemptIdx < this.headerCandidates.length) {
      this.headerAttemptIdx++;
      this.startPlayback(false);
      return true;
    }
    return false;
  }

  private currentAttemptHeaders(): Record<string, string> {
    if (this.headerAttemptIdx >= 0 && this.headerAttemptIdx < this.headerCandidates.length) {
      return this.headerCandidates[this.headerAttemptIdx];
    }
    return {};
  }

  private attachSource(player: media.AVPlayer, epoch: number): void {
    const url = this.mediaItem.url;
    const useMediaSource = this.headerAttemptIdx < this.headerCandidates.length;
    const emptyHeaders: Record<string, string> = {};
    const activeHeaders: Record<string, string> = useMediaSource ? this.currentAttemptHeaders() : emptyHeaders;
    const headerKeys = Object.keys(activeHeaders);
    if (useMediaSource && headerKeys.length > 0) {
      try {
        const src = media.createMediaSourceWithUrl(url, activeHeaders);
        player.setMediaSource(src).catch(() => {
          if (!this.disposed && epoch === this.loadEpoch && this.avPlayer === player) {
            if (!this.tryFallbackHeaderStrategy(epoch)) {
              this.scheduleTerminalError(epoch);
            }
          }
        });
        return;
      } catch (_e) {}
    }
    try { player.url = url; } catch (_e) {
      if (!this.disposed && epoch === this.loadEpoch) {
        if (!this.tryFallbackHeaderStrategy(epoch)) {
          this.scheduleTerminalError(epoch);
        }
      }
    }
  }

  private bindPlayerEvents(player: media.AVPlayer, epoch: number): void {
    player.on('stateChange', (state: string) => {
      if (this.disposed || epoch !== this.loadEpoch || this.avPlayer !== player) { return; }
      this.playerState = state;
      if (state === 'initialized') {
        if (this.surfaceId.length === 0) {
          this.pendingPrepare = true;
          return;
        }
        this.bindSurfaceAndPrepare(player, epoch);
      } else if (state === 'prepared') {
        this.clearPrepareTimer();
        this.clearErrorTimer();
        this.isBuffering = false;
        this.errorMessage = '';
        if (player.duration > 0) { this.durationMs = player.duration; }
        this.applyVolumeAndSpeed(player);
        if (!this.appInForeground) { return; }
        player.play().catch(() => {
          if (!this.disposed && epoch === this.loadEpoch && this.avPlayer === player) {
            if (!this.tryFallbackHeaderStrategy(epoch)) {
              this.scheduleTerminalError(epoch);
            }
          }
        });
      } else if (state === 'playing') {
        this.clearPrepareTimer();
        this.clearErrorTimer();
        this.pausedByAudioInterrupt = false;
        this.isPlaying = true;
        this.isBuffering = false;
        this.isCompleted = false;
        this.errorMessage = '';
        this.scheduleHudAutoHide();
      } else if (state === 'paused') {
        this.isPlaying = false;
        this.clearHudTimer();
      } else if (state === 'completed') {
        this.isPlaying = false;
        this.isCompleted = true;
        this.showControls = true;
        this.clearHudTimer();
      } else if (state === 'error') {
        this.clearPrepareTimer();
        if (this.tryFallbackHeaderStrategy(epoch)) { return; }
        this.scheduleTerminalError(epoch);
      }
    });

    player.on('durationUpdate', (dur: number) => {
      if (this.disposed || epoch !== this.loadEpoch) { return; }
      if (dur > 0) { this.durationMs = dur; }
    });

    player.on('timeUpdate', (ms: number) => {
      if (this.disposed || epoch !== this.loadEpoch || this.isSeeking) { return; }
      if (ms > 0) {
        this.clearPrepareTimer();
        this.clearErrorTimer();
        if (this.errorMessage.length > 0) { this.errorMessage = ''; }
      }
      if (Math.abs(ms - this.lastTimeReportMs) >= 250) {
        this.lastTimeReportMs = ms;
        this.currentTimeMs = ms;
      }
    });

    player.on('videoSizeChange', (w: number, h: number) => {
      if (this.disposed || epoch !== this.loadEpoch) { return; }
      if (w > 0 && h > 0) {
        this.hasVideoTrack = true;
        this.videoRatio = this.clampRatio(w / h);
        if (this.isFullscreen) {
          const preferLandscape = this.videoRatio >= 1.0;
          if (preferLandscape !== this.lastPreferLandscape) {
            this.lastPreferLandscape = preferLandscape;
            this.onFullscreenChange(true, preferLandscape);
          }
        }
      } else {
        this.hasVideoTrack = false;
      }
    });

    player.on('bufferingUpdate', (infoType: media.BufferingInfoType, _val: number) => {
      if (this.disposed || epoch !== this.loadEpoch) { return; }
      if (infoType === media.BufferingInfoType.BUFFERING_START) { this.isBuffering = true; }
      else if (infoType === media.BufferingInfoType.BUFFERING_END) { this.isBuffering = false; }
    });

    player.on('audioInterrupt', (event: audio.InterruptEvent) => {
      if (this.disposed || epoch !== this.loadEpoch || this.avPlayer !== player || !event) { return; }
      if (event.forceType === audio.InterruptForceType.INTERRUPT_FORCE) {
        if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
          event.hintType === audio.InterruptHint.INTERRUPT_HINT_STOP) {
          this.pausedByAudioInterrupt = this.isPlaying;
          this.isPlaying = false;
          this.clearHudTimer();
        } else if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_DUCK) {
          if (!this.isMuted) { try { player.setVolume(0.25); } catch (_e) {} }
        } else if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_UNDUCK) {
          if (!this.isMuted) { try { player.setVolume(1); } catch (_e) {} }
        }
      } else if (event.forceType === audio.InterruptForceType.INTERRUPT_SHARE) {
        if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_RESUME) {
          if (this.pausedByAudioInterrupt && this.appInForeground && this.playerState === 'paused') {
            this.pausedByAudioInterrupt = false;
            try { player.play().catch(() => {}); } catch (_e) {}
          }
        } else if (event.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE) {
          if (this.isPlaying) {
            this.pausedByAudioInterrupt = true;
            try { player.pause().catch(() => {}); } catch (_e) {}
          }
        }
      }
    });

    player.on('error', (_err: BusinessError) => {
      if (this.disposed || epoch !== this.loadEpoch) { return; }
      // Ignore non-fatal warnings while AVPlayer is still initializing, preparing, or playing normally
      const st = player.state;
      if (st === 'playing' || st === 'prepared' || st === 'paused' || st === 'initialized' || st === 'idle') { return; }
      this.clearPrepareTimer();
      if (this.tryFallbackHeaderStrategy(epoch)) { return; }
      this.scheduleTerminalError(epoch);
    });
  }

  private applyVolumeAndSpeed(player: media.AVPlayer): void {
    if (this.isMuted) {
      try { player.setVolume(0); } catch (_e) {}
    }
    try {
      const preset = SPEED_PRESETS[this.speedIndex];
      if (preset && this.speedIndex !== 1) { player.setSpeed(preset.speed); }
    } catch (_e) {}
  }

  private togglePlayPause(): void {
    const p = this.avPlayer;
    if (p === null) { this.startPlayback(); return; }
    fireHaptic(HAPTIC_TICK);
    this.pausedByAudioInterrupt = false;
    if (this.isCompleted) {
      this.isCompleted = false;
      try { p.seek(0); p.play().catch(() => {}); } catch (_e) {}
      return;
    }
    if (this.isPlaying) {
      try { p.pause().catch(() => {}); } catch (_e) {}
    } else if (this.playerState === 'prepared' || this.playerState === 'paused' || this.playerState === 'completed') {
      try { p.play().catch(() => {}); } catch (_e) {}
    } else if (this.errorMessage.length > 0) {
      this.startPlayback();
    }
  }

  private toggleMute(): void {
    this.isMuted = !this.isMuted;
    fireHaptic(HAPTIC_TICK);
    if (this.avPlayer !== null) {
      try { this.avPlayer.setVolume(this.isMuted ? 0 : 1); } catch (_e) {}
    }
    this.scheduleHudAutoHide();
  }

  private cycleSpeed(): void {
    this.speedIndex = (this.speedIndex + 1) % SPEED_PRESETS.length;
    fireHaptic(HAPTIC_TICK);
    if (this.avPlayer !== null && (this.playerState === 'prepared' || this.playerState === 'playing' || this.playerState === 'paused')) {
      try { this.avPlayer.setSpeed(SPEED_PRESETS[this.speedIndex].speed); } catch (_e) {}
    }
    this.scheduleHudAutoHide();
  }

  private toggleFullscreen(): void {
    if (this.isMiniMode) {
      this.setMiniMode(false);
      return;
    }
    this.isFullscreen = !this.isFullscreen;
    const preferLandscape = this.isFullscreen && this.videoRatio >= 1.0;
    this.lastPreferLandscape = preferLandscape;
    fireHaptic(HAPTIC_TICK);
    this.onFullscreenChange(this.isFullscreen, preferLandscape);
    this.scheduleHudAutoHide();
  }

  private setMiniMode(mini: boolean): void {
    if (this.isMiniMode === mini) { return; }
    fireHaptic(HAPTIC_TICK);
    if (mini && this.isFullscreen) {
      this.isFullscreen = false;
      this.lastPreferLandscape = false;
      this.onFullscreenChange(false, false);
    }
    this.runAnimated(MOTION_SHEET, () => {
      this.isMiniMode = mini;
      if (mini) {
        this.placeMiniDefault();
        this.showControls = false;
        this.clearHudTimer();
      } else {
        this.showControls = true;
        this.scheduleHudAutoHide();
      }
    });
    this.onMiniModeChange(mini);
  }

  private seekTo(targetMs: number): void {
    if (this.avPlayer === null || this.durationMs <= 0) { return; }
    const clamped = Math.max(0, Math.min(this.durationMs, Math.round(targetMs)));
    this.currentTimeMs = clamped;
    this.lastTimeReportMs = clamped;
    if (this.playerState === 'prepared' || this.playerState === 'playing' || this.playerState === 'paused' || this.playerState === 'completed') {
      try { this.avPlayer.seek(clamped); } catch (_e) {}
    }
  }

  private formatMs(ms: number): string {
    const sec = Math.max(0, Math.floor(ms / 1000));
    const h = Math.floor(sec / 3600);
    const m = Math.floor((sec % 3600) / 60);
    const s = sec % 60;
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return h > 0 ? `${h}:${pad(m)}:${pad(s)}` : `${pad(m)}:${pad(s)}`;
  }

  private progressRatio(): number {
    if (this.durationMs <= 0) { return 0; }
    const active = this.isSeeking ? this.seekPreviewMs : this.currentTimeMs;
    return Math.max(0, Math.min(1, active / this.durationMs));
  }

  @Builder private HudIconBtn(icon: Resource, onTap: () => void, size: number = 36, iconSize: number = 18) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image(icon).width(iconSize).height(iconSize).fillColor('#FFFFFF')
    }.width(size).height(size).backgroundColor('#4D000000').onClick(() => onTap())
  }

  @Builder private AudioPlaceholder() {
    Column({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_volume_on')).width(this.isMiniMode ? 22 : 34).height(this.isMiniMode ? 22 : 34).fillColor('#FFFFFF')
      }.width(this.isMiniMode ? 44 : 76).height(this.isMiniMode ? 44 : 76).borderRadius(this.isMiniMode ? 22 : 38).backgroundColor('#33FFFFFF')
      if (!this.isMiniMode) {
        Text(this.mediaItem.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').maxLines(2).textAlign(TextAlign.Center).padding({ left: 24, right: 24 })
        Text(this.mediaItem.formatLabel).fontSize(12).fontColor('#CCFFFFFF')
      }
    }.justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
  }

  @Builder private ImmersiveHud() {
    Stack({ alignContent: Alignment.Center }) {
      // Top bar
      Column() {
        Row({ space: 8 }) {
          this.HudIconBtn($r('app.media.ic_close'), () => this.onClose())
          Column({ space: 2 }) {
            Text(this.mediaItem.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(MediaSniffer.formatMetaLine(this.mediaItem)).fontSize(11).fontColor('#CCFFFFFF').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          if (!this.anchoredBox()) {
            this.HudIconBtn($r('app.media.ic_pip'), () => this.setMiniMode(true))
          }
          if (MediaSniffer.isDirectDownloadable(this.mediaItem)) {
            this.HudIconBtn($r('app.media.ic_download'), () => this.onDownload(this.mediaItem))
          }
          this.HudIconBtn($r('app.media.ic_copy'), () => this.onCopyUrl(this.mediaItem.url))
        }
        .width('100%')
        .padding({
          top: this.hudTopPad(),
          left: this.hudLeftPad(),
          right: this.hudRightPad(),
          bottom: 18
        })
        .linearGradient({ direction: GradientDirection.Bottom, colors: [['#B3000000', 0.0], ['#00000000', 1.0]] })
        .onClick(() => {})
        Blank()
        // Bottom controls bar
        Column({ space: 6 }) {
          if (this.durationMs > 0) {
            Row({ space: 8 }) {
              Text(this.formatMs(this.isSeeking ? this.seekPreviewMs : this.currentTimeMs))
                .fontSize(11).fontColor('#E6FFFFFF').width(44).textAlign(TextAlign.Center)
              Slider({
                value: this.isSeeking ? this.seekPreviewMs : this.currentTimeMs,
                min: 0,
                max: this.durationMs,
                style: SliderStyle.OutSet
              })
                .layoutWeight(1)
                .blockColor('#FFFFFF')
                .trackColor('#4DFFFFFF')
                .selectedColor(this.palette.accent)
                .trackThickness(3)
                .onChange((val: number, mode: SliderChangeMode) => {
                  if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
                    this.isSeeking = true;
                    this.seekPreviewMs = val;
                    this.clearHudTimer();
                  } else {
                    this.isSeeking = false;
                    this.seekTo(val);
                    this.scheduleHudAutoHide();
                  }
                })
              Text(this.formatMs(this.durationMs))
                .fontSize(11).fontColor('#CCFFFFFF').width(44).textAlign(TextAlign.Center)
            }.width('100%').alignItems(VerticalAlign.Center)
          }

          Row({ space: 10 }) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              Image(this.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play')).width(20).height(20).fillColor('#FFFFFF')
            }.width(40).height(40).backgroundColor('#4D000000').onClick(() => this.togglePlayPause())
            if (!this.isBuffering && this.isPlaying && this.durationMs <= 0 && MediaSniffer.isStreamKind(this.mediaItem.kind)) {
              Row({ space: 5 }) {
                Row().width(6).height(6).borderRadius(3).backgroundColor(this.palette.danger)
                Text(this.t('流媒体直播', 'Live Stream')).fontSize(12).fontColor('#E6FFFFFF')
              }.padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12).backgroundColor('#4D000000')
            }
            Blank()
            Button({ type: ButtonType.Capsule, stateEffect: true }) {
              Text(SPEED_PRESETS[this.speedIndex].label).fontSize(12).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
            }.height(32).padding({ left: 11, right: 11 }).backgroundColor('#4D000000').onClick(() => this.cycleSpeed())
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              Image(this.isMuted ? $r('app.media.ic_volume_off') : $r('app.media.ic_volume_on')).width(18).height(18).fillColor('#FFFFFF')
            }.width(36).height(36).backgroundColor('#4D000000').onClick(() => this.toggleMute())
            this.HudIconBtn($r('app.media.ic_fullscreen'), () => this.toggleFullscreen(), 36, 18)
          }.width('100%').alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({
          top: 20,
          left: this.hudLeftPad(),
          right: this.hudRightPad(),
          bottom: this.hudBottomPad()
        })
        .linearGradient({ direction: GradientDirection.Top, colors: [['#CC000000', 0.0], ['#00000000', 1.0]] })
        .onClick(() => {})
      }.width('100%').height('100%')

      // Center play/pause emblem
      if (!this.isBuffering && this.errorMessage.length === 0) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image(this.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play')).width(28).height(28).fillColor('#FFFFFF')
        }.width(60).height(60).backgroundColor('#73000000').border({ width: 0.8, color: '#40FFFFFF' })
          .onClick(() => this.togglePlayPause())
      }
    }
    .width('100%').height('100%')
    .onClick(() => this.toggleHud())
    .transition(TransitionEffect.OPACITY.animation({ duration: resolveMotionDuration(MOTION_MICRO, this.reducedMotion), curve: Curve.FastOutSlowIn }))
  }

  @Builder private MiniHud() {
    Stack({ alignContent: Alignment.BottomStart }) {
      if (this.showControls) {
        Stack({ alignContent: Alignment.Center }) {
          Row() {
            this.HudIconBtn($r('app.media.ic_close'), () => this.onClose(), 28, 14)
            Blank()
            this.HudIconBtn($r('app.media.ic_fullscreen'), () => this.setMiniMode(false), 28, 15)
          }.width('100%').padding(6).position({ x: 0, y: 0 })

          if (!this.isBuffering && this.errorMessage.length === 0) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              Image(this.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play')).width(18).height(18).fillColor('#FFFFFF')
            }.width(38).height(38).backgroundColor('#80000000').onClick(() => this.togglePlayPause())
          }
        }.width('100%').height('100%').backgroundColor('#4D000000').onClick(() => this.toggleHud())
          .transition(TransitionEffect.OPACITY.animation({ duration: resolveMotionDuration(MOTION_MICRO, this.reducedMotion), curve: Curve.FastOutSlowIn }))
      }
      if (this.durationMs > 0) {
        Row() {
          Row().width(`${Math.round(this.progressRatio() * 100)}%`).height(2.5).backgroundColor(this.palette.accent)
        }.width('100%').height(2.5).backgroundColor('#33FFFFFF').hitTestBehavior(HitTestMode.None)
      }
    }.width('100%').height('100%').hitTestBehavior(this.showControls ? HitTestMode.Default : HitTestMode.None)
  }

  build() {
    Stack({ alignContent: (this.isMiniMode || this.anchoredBox()) ? Alignment.TopStart : Alignment.Center }) {
      // Single persistent surface container across Immersive <-> Floating Mini-Window
      Stack({ alignContent: Alignment.Center }) {
        // Persistent XComponent (never destroyed across mode toggle; HitTestMode.None so video never eats taps)
        XComponent({
          type: XComponentType.SURFACE,
          controller: this.xcController
        })
          .width(this.hasVideoTrack ? '100%' : 1)
          .height(this.hasVideoTrack ? '100%' : 1)
          .aspectRatio(this.hasVideoTrack ? this.videoRatio : 1)
          .constraintSize({ maxWidth: '100%', maxHeight: '100%' })
          .opacity(this.hasVideoTrack ? 1 : 0)
          .hitTestBehavior(HitTestMode.None)
          .onLoad(() => {
            this.surfaceId = this.xcController.getXComponentSurfaceId();
            if (this.avPlayer === null && !this.disposed) {
              this.startPlayback();
            } else if (this.avPlayer !== null && (this.playerState === 'initialized' || this.pendingPrepare)) {
              this.bindSurfaceAndPrepare(this.avPlayer, this.loadEpoch);
            }
          })

        if (!this.hasVideoTrack && this.errorMessage.length === 0) {
          this.AudioPlaceholder()
        }

        // Full-bleed tap catcher: always reachable when HUD is hidden (no invisible HUD children in tree)
        Column().width('100%').height('100%').backgroundColor('#01000000')
          .onClick(() => {
            if (!this.isDraggingMini && Date.now() - this.lastDragEndMs > 250) { this.toggleHud(); }
          })

        // Buffering spinner
        if (this.isBuffering && this.errorMessage.length === 0) {
          LoadingProgress().width(this.isMiniMode ? 28 : 42).height(this.isMiniMode ? 28 : 42).color('#FFFFFF')
            .hitTestBehavior(HitTestMode.None)
        }

        // Error state
        if (this.errorMessage.length > 0) {
          Column({ space: 10 }) {
            Text(this.isMiniMode ? this.t('播放失败', 'Playback failed') : this.errorMessage)
              .fontSize(this.isMiniMode ? 12 : 14).fontColor('#FFFFFF').textAlign(TextAlign.Center).padding({ left: 16, right: 16 }).lineHeight(20)
            Row({ space: 8 }) {
              if (!this.isMiniMode) {
                Button(this.t('刷新网页重获', 'Reload Page')).height(34).fontSize(12).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(17).padding({ left: 14, right: 14 })
                  .onClick(() => { fireHaptic(HAPTIC_TICK); this.onRefreshSource(); })
              }
              Button(this.t('重试', 'Retry')).height(this.isMiniMode ? 28 : 34).fontSize(12).fontWeight(FontWeight.Medium)
                .fontColor(this.isMiniMode ? this.palette.onAccent : '#FFFFFF').backgroundColor(this.isMiniMode ? this.palette.accent : '#33FFFFFF').borderRadius(17).padding({ left: 14, right: 14 })
                .onClick(() => this.startPlayback())
              if (!this.isMiniMode) {
                Button(this.t('复制链接', 'Copy URL')).height(34).fontSize(12).fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF').backgroundColor('#33FFFFFF').borderRadius(17).padding({ left: 14, right: 14 })
                  .onClick(() => this.onCopyUrl(this.mediaItem.url))
              }
            }
          }.padding(12).borderRadius(14).backgroundColor('#CC141518').alignItems(HorizontalAlign.Center)
        }

        if (this.isMiniMode) {
          this.MiniHud()
        } else if (this.showControls) {
          this.ImmersiveHud()
        }
      }
      .width(this.isMiniMode ? MINI_WIDTH_VP : (this.anchoredBox() && this.anchorRect !== null ? this.anchorRect.width : '100%'))
      .height(this.isMiniMode ? this.miniHeight() : (this.anchoredBox() && this.anchorRect !== null ? this.anchorRect.height : '100%'))
      .backgroundColor('#000000')
      .borderRadius(this.isMiniMode ? 14 : 0)
      .clip(true)
      .border({ width: this.isMiniMode ? 1 : 0, color: '#4DFFFFFF' })
      .shadow(this.isMiniMode ? { radius: 22, color: '#66000000', offsetX: 0, offsetY: 6 } : { radius: 0, color: Color.Transparent })
      .translate(this.isMiniMode ? { x: this.miniX, y: this.miniY } : (this.anchoredBox() && this.anchorRect !== null ? { x: this.anchorRect.x, y: this.anchorRect.y } : { x: 0, y: 0 }))
      .hitTestBehavior(HitTestMode.Default)
      .expandSafeArea([SafeAreaType.SYSTEM], (this.isMiniMode || this.anchoredBox()) ? [] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .parallelGesture(
        PanGesture({ direction: PanDirection.All, distance: 10 })
          .onActionStart(() => {
            if (!this.isMiniMode) { return; }
            this.isDraggingMini = true;
            this.dragStartX = this.miniX;
            this.dragStartY = this.miniY;
          })
          .onActionUpdate((e: GestureEvent) => {
            if (!this.isMiniMode || !e) { return; }
            this.miniX = this.dragStartX + e.offsetX;
            this.miniY = this.dragStartY + e.offsetY;
          })
          .onActionEnd(() => {
            if (!this.isMiniMode) { return; }
            this.isDraggingMini = false;
            this.lastDragEndMs = Date.now();
            this.snapMiniToNearestEdge(this.miniX, this.miniY, true);
          })
          .onActionCancel(() => {
            if (!this.isMiniMode) { return; }
            this.isDraggingMini = false;
            this.lastDragEndMs = Date.now();
            this.snapMiniToNearestEdge(this.miniX, this.miniY, true);
          })
      )
    }
    .width('100%').height('100%')
    .hitTestBehavior((this.isMiniMode || this.anchoredBox()) ? HitTestMode.None : HitTestMode.Default)
    .expandSafeArea([SafeAreaType.SYSTEM], (this.isMiniMode || this.anchoredBox()) ? [] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(TransitionEffect.OPACITY.animation({ duration: resolveMotionDuration(MOTION_STANDARD, this.reducedMotion), curve: Curve.FastOutSlowIn }))
  }
}

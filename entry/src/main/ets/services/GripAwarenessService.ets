import { sensor } from '@kit.SensorServiceKit';
import { motion } from '@kit.MultimodalAwarenessKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { display } from '@kit.ArkUI';

export type GripHand = 'left' | 'right';
export type GripDetectionSource = 'ai_holding' | 'ai_operating' | 'gravity_tilt' | 'touch' | 'default';
export type ScreenFormFactor = 'compact_phone' | 'wide_phone' | 'fold_expanded' | 'fold_half';

export interface GripState {
  hand: GripHand;
  source: GripDetectionSource;
  tiltAngleDeg: number;
  formFactor: ScreenFormFactor;
  isFoldable: boolean;
  isFoldExpanded: boolean;
}

export type GripChangeListener = (state: GripState) => void;

export class GripAwarenessService {
  private running: boolean = false;
  private listener: GripChangeListener | null = null;
  private hand: GripHand = 'right';
  private source: GripDetectionSource = 'default';
  private formFactor: ScreenFormFactor = 'wide_phone';
  private foldable: boolean = false;
  private foldExpanded: boolean = false;
  private gx: number = 0;
  private gy: number = 9.8;
  private tiltDeg: number = 0;
  private aiLocked: boolean = false;
  private pendingHand: GripHand | null = null;
  private pendingSince: number = 0;
  private votes: number[] = [];

  private onHolding = (s: motion.HoldingHandStatus): void => {
    if (deviceInfo.sdkApiVersion < 20) { return; }
    if (s === motion.HoldingHandStatus.LEFT_HAND_HELD) { this.aiLocked = true; this.emit('left', 'ai_holding'); }
    else if (s === motion.HoldingHandStatus.RIGHT_HAND_HELD) { this.aiLocked = true; this.emit('right', 'ai_holding'); }
    else { this.aiLocked = false; }
  };

  private onOperating = (s: motion.OperatingHandStatus): void => {
    if (deviceInfo.sdkApiVersion < 15) { return; }
    if (s === motion.OperatingHandStatus.LEFT_HAND_OPERATED) { this.emit('left', 'ai_operating'); }
    else if (s === motion.OperatingHandStatus.RIGHT_HAND_OPERATED) { this.emit('right', 'ai_operating'); }
  };

  private onFold = (s: display.FoldStatus): void => { this.applyFold(s); };

  private onGravity = (d: sensor.GravityResponse): void => {
    if (!d) { return; }
    this.gx = this.gx * 0.75 + d.x * 0.25;
    this.gy = this.gy * 0.75 + d.y * 0.25;
    if (Math.abs(this.gy) < 3.2) { this.pendingHand = null; return; }
    const roll = Math.atan2(this.gx, Math.abs(this.gy)) * 57.29578;
    this.tiltDeg = Math.round(roll * 10) / 10;
    if (this.aiLocked) { return; }
    const thresh: number = (this.formFactor === 'wide_phone' || this.foldExpanded) ? 6.8 : 8.5;
    const cand: GripHand | null = roll >= thresh ? 'right' : (roll <= -thresh ? 'left' : null);
    if (cand === null || cand === this.hand) { this.pendingHand = null; return; }
    const now = Date.now();
    if (this.pendingHand !== cand) { this.pendingHand = cand; this.pendingSince = now; return; }
    if (now - this.pendingSince >= 360) { this.pendingHand = null; this.emit(cand, 'gravity_tilt'); }
  };

  public start(cb: GripChangeListener): void {
    this.listener = cb;
    this.refreshDisplay();
    if (this.running) { this.notify(); return; }
    this.running = true;
    try {
      this.foldable = display.isFoldable();
      if (this.foldable) {
        this.applyFold(display.getFoldStatus());
        display.on('foldStatusChange', this.onFold);
      }
    } catch (_e) { this.foldable = false; }

    try {
      if (deviceInfo.sdkApiVersion >= 15 && canIUse('SystemCapability.MultimodalAwareness.Motion')) {
        try {
          const r = motion.getRecentOperatingHandStatus();
          if (r === motion.OperatingHandStatus.LEFT_HAND_OPERATED) { this.hand = 'left'; this.source = 'ai_operating'; }
          else if (r === motion.OperatingHandStatus.RIGHT_HAND_OPERATED) { this.hand = 'right'; this.source = 'ai_operating'; }
        } catch (_e) {}
        if (deviceInfo.sdkApiVersion >= 20) { try { motion.on('holdingHandChanged', this.onHolding); } catch (_e) {} }
        try { motion.on('operatingHandChanged', this.onOperating); } catch (_e) {}
      }
    } catch (_e) {}

    try { sensor.on(sensor.SensorId.GRAVITY, this.onGravity, { interval: 100000000 }); } catch (_e) {}
    this.notify();
  }

  public stop(): void {
    if (!this.running) { return; }
    this.running = false;
    this.listener = null;
    this.pendingHand = null;
    this.aiLocked = false;
    try { if (this.foldable) { display.off('foldStatusChange', this.onFold); } } catch (_e) {}
    try {
      if (deviceInfo.sdkApiVersion >= 15 && canIUse('SystemCapability.MultimodalAwareness.Motion')) {
        if (deviceInfo.sdkApiVersion >= 20) { try { motion.off('holdingHandChanged', this.onHolding); } catch (_e) {} }
        try { motion.off('operatingHandChanged', this.onOperating); } catch (_e) {}
      }
    } catch (_e) {}
    try { sensor.off(sensor.SensorId.GRAVITY, this.onGravity); } catch (_e) {}
  }

  public updateViewportSize(wVp: number, hVp: number): void {
    if (wVp <= 0 || hVp <= 0) { return; }
    const prevForm = this.formFactor;
    const prevExp = this.foldExpanded;
    if (wVp >= 560) {
      this.foldExpanded = true;
      if (this.formFactor !== 'fold_half') { this.formFactor = 'fold_expanded'; }
    } else {
      this.foldExpanded = false;
      this.formFactor = (hVp / wVp <= 1.92 || wVp >= 395) ? 'wide_phone' : 'compact_phone';
    }
    if (prevForm !== this.formFactor || prevExp !== this.foldExpanded) { this.notify(); }
  }

  public recordTouchPoint(nx: number, ny: number): void {
    if (this.aiLocked || ny < 0.45) { return; }
    const v = nx <= 0.33 ? -1 : (nx >= 0.67 ? 1 : 0);
    if (v === 0) { return; }
    this.votes.push(v);
    if (this.votes.length > 3) { this.votes.shift(); }
    let sum = 0;
    for (let i = 0; i < this.votes.length; i++) { sum += this.votes[i]; }
    if (sum <= -2) { this.emit('left', 'touch'); }
    else if (sum >= 2) { this.emit('right', 'touch'); }
  }

  public getState(): GripState {
    return {
      hand: this.hand, source: this.source, tiltAngleDeg: this.tiltDeg,
      formFactor: this.formFactor, isFoldable: this.foldable, isFoldExpanded: this.foldExpanded
    };
  }

  public static getSourceLabel(s: GripDetectionSource): string {
    return s === 'ai_holding' ? 'AI 握持' : (s === 'ai_operating' ? '操作手感知' : (s === 'gravity_tilt' ? '倾角感知' : (s === 'touch' ? '拇指热区' : '智能自适应')));
  }

  public static getFormFactorLabel(f: ScreenFormFactor): string {
    return f === 'fold_expanded' ? '折叠展开' : (f === 'fold_half' ? '折叠悬停' : (f === 'wide_phone' ? '阔屏适配' : '单手模式'));
  }

  private refreshDisplay(): void {
    try {
      const d = display.getDefaultDisplaySync();
      if (d && d.densityPixels > 0) { this.updateViewportSize(d.width / d.densityPixels, d.height / d.densityPixels); }
    } catch (_e) {}
  }

  private applyFold(s: display.FoldStatus): void {
    if (s === display.FoldStatus.FOLD_STATUS_EXPANDED) { this.foldExpanded = true; this.formFactor = 'fold_expanded'; }
    else if (s === display.FoldStatus.FOLD_STATUS_HALF_FOLDED) { this.foldExpanded = true; this.formFactor = 'fold_half'; }
    else { this.foldExpanded = false; this.refreshDisplay(); }
    this.notify();
  }

  private emit(h: GripHand, s: GripDetectionSource): void {
    if (h === this.hand && s === this.source) { return; }
    this.hand = h; this.source = s; this.notify();
  }

  private notify(): void { if (this.listener !== null) { this.listener(this.getState()); } }
}

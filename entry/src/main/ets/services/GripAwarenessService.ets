import { sensor } from '@kit.SensorServiceKit';
import { motion } from '@kit.MultimodalAwarenessKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { ScreenFormFactor } from '../model/LayoutMetrics';

export { ScreenFormFactor };
export type GripHand = 'left' | 'right';
export type GripDetectionSource = 'ai_holding' | 'ai_operating' | 'gravity_tilt' | 'touch' | 'default';
export interface GripState { hand: GripHand; source: GripDetectionSource; }
type GripChangeListener = (state: GripState) => void;

export class GripAwarenessService {
  private running: boolean = false;
  private listener: GripChangeListener | null = null;
  private hand: GripHand = 'right';
  private source: GripDetectionSource = 'default';
  private formFactor: ScreenFormFactor = 'compact_phone';
  private gx: number = 0;
  private gy: number = 9.8;
  private aiLocked: boolean = false;
  private gravitySubscribed: boolean = false;
  private pendingHand: GripHand | null = null;
  private pendingSince: number = 0;
  private votes: number[] = [];

  private subscribeGravity(): void {
    if (this.gravitySubscribed || this.aiLocked || !this.running) { return; }
    try { sensor.on(sensor.SensorId.GRAVITY, this.onGravity, { interval: 200000000 }); this.gravitySubscribed = true; } catch (_e) {}
  }
  private unsubscribeGravity(): void {
    if (!this.gravitySubscribed) { return; }
    this.gravitySubscribed = false;
    try { sensor.off(sensor.SensorId.GRAVITY, this.onGravity); } catch (_e) {}
  }

  private onHolding = (s: motion.HoldingHandStatus): void => {
    if (deviceInfo.sdkApiVersion < 20) { return; }
    if (s === motion.HoldingHandStatus.LEFT_HAND_HELD) { this.aiLocked = true; this.unsubscribeGravity(); this.emit('left', 'ai_holding'); }
    else if (s === motion.HoldingHandStatus.RIGHT_HAND_HELD) { this.aiLocked = true; this.unsubscribeGravity(); this.emit('right', 'ai_holding'); }
    else { this.aiLocked = false; this.subscribeGravity(); }
  };
  private onOperating = (s: motion.OperatingHandStatus): void => {
    if (deviceInfo.sdkApiVersion < 15) { return; }
    if (s === motion.OperatingHandStatus.LEFT_HAND_OPERATED) { this.emit('left', 'ai_operating'); }
    else if (s === motion.OperatingHandStatus.RIGHT_HAND_OPERATED) { this.emit('right', 'ai_operating'); }
  };
  private onGravity = (d: sensor.GravityResponse): void => {
    if (!d || this.aiLocked) { return; }
    this.gx = this.gx * 0.75 + d.x * 0.25; this.gy = this.gy * 0.75 + d.y * 0.25;
    if (Math.abs(this.gy) < 3.2) { this.pendingHand = null; return; }
    const roll = Math.atan2(this.gx, Math.abs(this.gy)) * 57.29578;
    const thresh: number = (this.formFactor === 'fold_expanded' || this.formFactor === 'fold_half' || this.formFactor === 'tablet_wide')
      ? 6.2 : (this.formFactor === 'wide_phone' ? 6.5 : (this.formFactor === 'cover_square' ? 9.5 : 8.5));
    const cand: GripHand | null = roll >= thresh ? 'right' : (roll <= -thresh ? 'left' : null);
    if (cand === null || cand === this.hand) { this.pendingHand = null; return; }
    const now = Date.now();
    if (this.pendingHand !== cand) { this.pendingHand = cand; this.pendingSince = now; return; }
    if (now - this.pendingSince >= 360) { this.pendingHand = null; this.emit(cand, 'gravity_tilt'); }
  };

  public start(cb: GripChangeListener): void {
    this.listener = cb;
    if (this.running) { this.notify(); return; }
    this.running = true;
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
    this.subscribeGravity(); this.notify();
  }

  public stop(): void {
    if (!this.running) { return; }
    this.running = false; this.listener = null; this.pendingHand = null; this.aiLocked = false;
    try {
      if (deviceInfo.sdkApiVersion >= 15 && canIUse('SystemCapability.MultimodalAwareness.Motion')) {
        if (deviceInfo.sdkApiVersion >= 20) { try { motion.off('holdingHandChanged', this.onHolding); } catch (_e) {} }
        try { motion.off('operatingHandChanged', this.onOperating); } catch (_e) {}
      }
    } catch (_e) {}
    this.unsubscribeGravity();
  }

  public setFormFactor(f: ScreenFormFactor): void {
    this.formFactor = f;
  }

  public recordTouchPoint(nx: number, ny: number): void {
    if (this.aiLocked || ny < 0.45) { return; }
    const v = nx <= 0.33 ? -1 : (nx >= 0.67 ? 1 : 0); if (v === 0) { return; }
    this.votes.push(v); if (this.votes.length > 3) { this.votes.shift(); }
    let sum = 0; for (let i = 0; i < this.votes.length; i++) { sum += this.votes[i]; }
    if (sum <= -2) { this.emit('left', 'touch'); } else if (sum >= 2) { this.emit('right', 'touch'); }
  }

  public getState(): GripState {
    return { hand: this.hand, source: this.source };
  }
  public static getSourceLabel(s: GripDetectionSource): string {
    return s === 'ai_holding' ? 'AI 握持' : (s === 'ai_operating' ? '操作手感知' : (s === 'gravity_tilt' ? '倾角感知' : (s === 'touch' ? '拇指热区' : '智能自适应')));
  }
  public static getFormFactorLabel(f: ScreenFormFactor): string {
    if (f === 'cover_square') { return '方屏外屏'; }
    if (f === 'phone_landscape') { return '横屏模式'; }
    if (f === 'tablet_wide') { return '宽屏平板'; }
    if (f === 'fold_expanded') { return '折叠展开'; }
    if (f === 'fold_half') { return '折叠悬停'; }
    return f === 'wide_phone' ? '阔屏适配' : '直板模式';
  }
  private emit(h: GripHand, s: GripDetectionSource): void { if (h === this.hand && s === this.source) { return; } this.hand = h; this.source = s; this.notify(); }
  private notify(): void { if (this.listener !== null) { this.listener(this.getState()); } }
}

import { BrowserTab, ToolbarPosition } from '../model/BrowserTypes';

export type ToolbarGestureAction = 'none' | 'switch_prev_tab' | 'switch_next_tab' | 'open_tab_switcher';
export type GestureAxisLock = 'none' | 'horizontal' | 'vertical';
export interface ToolbarGestureResult { action: ToolbarGestureAction; dragOffsetX: number; dragOffsetY: number; }

export const TOOLBAR_MAX_DRAG_OFFSET_VP: number = 72;
export const HORIZONTAL_TAB_SWITCH_THRESHOLD_VP: number = 56;
export const VERTICAL_SWITCHER_THRESHOLD_VP: number = 40;
export const GESTURE_AXIS_LOCK_THRESHOLD_VP: number = 8;
const VERTICAL_FLICK_MIN_OFFSET_VP: number = 20;
const VERTICAL_FLICK_MIN_VELOCITY: number = 420;

const HORIZONTAL_LOCK_BIAS: number = 1.15;
const RUBBER_BAND_LINEAR_KNEE_RATIO: number = 0.35;
const OPPOSITE_VERTICAL_MAX_OFFSET_VP: number = 14;

export function applyRubberBand(rawOffset: number, maxOffset: number = TOOLBAR_MAX_DRAG_OFFSET_VP): number {
  if (!Number.isFinite(rawOffset) || !Number.isFinite(maxOffset) || maxOffset <= 0 || rawOffset === 0) { return 0; }
  const absVal = Math.abs(rawOffset);
  const knee = maxOffset * RUBBER_BAND_LINEAR_KNEE_RATIO;
  if (absVal <= knee) { return rawOffset; }
  const rem = maxOffset - knee;
  const over = absVal - knee;
  return (rawOffset > 0 ? 1 : -1) * Math.min(maxOffset, knee + (rem * over) / (over + rem));
}

export function findAdjacentTabId(tabs: BrowserTab[], activeTabId: string, delta: number): string {
  if (tabs.length <= 1 || !Number.isFinite(delta)) { return ''; }
  const step = delta > 0 ? Math.floor(delta) : Math.ceil(delta);
  if (step === 0) { return ''; }
  let activeIdx = -1;
  for (let i = 0; i < tabs.length; i++) { if (tabs[i].id === activeTabId) { activeIdx = i; break; } }
  if (activeIdx < 0) { return ''; }
  const incog = tabs[activeIdx].isIncognito;
  const dir = step > 0 ? 1 : -1;
  let rem = Math.abs(step);
  for (let i = activeIdx + dir; i >= 0 && i < tabs.length; i += dir) {
    if (tabs[i].isIncognito === incog && --rem === 0) { return tabs[i].id; }
  }
  return '';
}

export function canSwitchAdjacentTab(tabs: BrowserTab[], activeTabId: string, delta: number): boolean {
  return findAdjacentTabId(tabs, activeTabId, delta).length > 0;
}

export class GestureController {
  public static readonly MAX_OFFSET_VP: number = TOOLBAR_MAX_DRAG_OFFSET_VP;
  public static readonly HORIZONTAL_TRIGGER_VP: number = HORIZONTAL_TAB_SWITCH_THRESHOLD_VP;
  public static readonly VERTICAL_TRIGGER_VP: number = VERTICAL_SWITCHER_THRESHOLD_VP;
  public static readonly AXIS_LOCK_THRESHOLD_VP: number = GESTURE_AXIS_LOCK_THRESHOLD_VP;

  private toolbarPosition: ToolbarPosition;
  private axisLock: GestureAxisLock = 'none';
  private tracking: boolean = false;
  private rawOffsetX: number = 0; private rawOffsetY: number = 0;
  private dragOffsetX: number = 0; private dragOffsetY: number = 0;

  constructor(toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM) { this.toolbarPosition = toolbarPosition; }
  public static findAdjacentTabId(tabs: BrowserTab[], activeTabId: string, delta: number): string { return findAdjacentTabId(tabs, activeTabId, delta); }
  public setToolbarPosition(position: ToolbarPosition): void { this.toolbarPosition = position; }
  public getToolbarPosition(): ToolbarPosition { return this.toolbarPosition; }
  public getAxisLock(): GestureAxisLock { return this.axisLock; }
  public isTracking(): boolean { return this.tracking; }
  public reset(): void { this.axisLock = 'none'; this.tracking = false; this.rawOffsetX = 0; this.rawOffsetY = 0; this.dragOffsetX = 0; this.dragOffsetY = 0; }
  public getPendingAction(): ToolbarGestureAction { return this.tracking ? this.evaluateAction() : 'none'; }
  public onPanCancel(): ToolbarGestureResult { this.reset(); return { action: 'none', dragOffsetX: 0, dragOffsetY: 0 }; }
  public onPanStart(toolbarPosition?: ToolbarPosition): ToolbarGestureResult {
    if (toolbarPosition !== undefined) { this.toolbarPosition = toolbarPosition; }
    this.reset(); this.tracking = true;
    return { action: 'none', dragOffsetX: 0, dragOffsetY: 0 };
  }
  public onPanUpdate(offsetX: number, offsetY: number, toolbarPosition?: ToolbarPosition): ToolbarGestureResult {
    if (toolbarPosition !== undefined) { this.toolbarPosition = toolbarPosition; }
    this.tracking = true;
    this.rawOffsetX = Number.isFinite(offsetX) ? offsetX : 0;
    this.rawOffsetY = Number.isFinite(offsetY) ? offsetY : 0;
    if (this.axisLock === 'none') {
      const absX = Math.abs(this.rawOffsetX); const absY = Math.abs(this.rawOffsetY); const lock = GestureController.AXIS_LOCK_THRESHOLD_VP;
      if (absX >= lock && (!this.isPullingTowardSwitcher(this.rawOffsetY) || absX >= absY * HORIZONTAL_LOCK_BIAS)) { this.axisLock = 'horizontal'; }
      else if (absY >= lock) { this.axisLock = 'vertical'; } else if (absX >= lock) { this.axisLock = 'horizontal'; }
    }
    this.dragOffsetX = this.axisLock === 'horizontal' ? applyRubberBand(this.rawOffsetX, GestureController.MAX_OFFSET_VP) : 0;
    this.dragOffsetY = this.axisLock === 'vertical'
      ? applyRubberBand(this.rawOffsetY, this.isPullingTowardSwitcher(this.rawOffsetY) ? GestureController.MAX_OFFSET_VP : OPPOSITE_VERTICAL_MAX_OFFSET_VP) : 0;
    return { action: 'none', dragOffsetX: this.dragOffsetX, dragOffsetY: this.dragOffsetY };
  }
  public onPanEnd(offsetX?: number, offsetY?: number, toolbarPosition?: ToolbarPosition, velocityY?: number): ToolbarGestureResult {
    if (toolbarPosition !== undefined) { this.toolbarPosition = toolbarPosition; }
    if (offsetX !== undefined && offsetY !== undefined) { this.onPanUpdate(offsetX, offsetY, this.toolbarPosition); }
    let action = this.evaluateAction();
    if (action === 'none' && this.axisLock === 'vertical' && velocityY !== undefined && Number.isFinite(velocityY)) {
      const toward = this.isPullingTowardSwitcher(this.rawOffsetY);
      const fastToward = this.toolbarPosition === ToolbarPosition.TOP
        ? velocityY >= VERTICAL_FLICK_MIN_VELOCITY
        : velocityY <= -VERTICAL_FLICK_MIN_VELOCITY;
      if (toward && Math.abs(this.rawOffsetY) >= VERTICAL_FLICK_MIN_OFFSET_VP && fastToward) {
        action = 'open_tab_switcher';
      }
    }
    this.reset();
    return { action: action, dragOffsetX: 0, dragOffsetY: 0 };
  }
  public getTriggerProgress(): number {
    if (!this.tracking || this.axisLock === 'none') { return 0; }
    if (this.axisLock === 'horizontal') { return Math.min(1, Math.abs(this.rawOffsetX) / GestureController.HORIZONTAL_TRIGGER_VP); }
    return this.isPullingTowardSwitcher(this.rawOffsetY) ? Math.min(1, Math.abs(this.rawOffsetY) / GestureController.VERTICAL_TRIGGER_VP) : 0;
  }
  private isPullingTowardSwitcher(offsetY: number): boolean { return this.toolbarPosition === ToolbarPosition.TOP ? offsetY > 0 : offsetY < 0; }
  private evaluateAction(): ToolbarGestureAction {
    if (this.axisLock === 'horizontal') {
      return this.rawOffsetX >= GestureController.HORIZONTAL_TRIGGER_VP ? 'switch_prev_tab'
        : (this.rawOffsetX <= -GestureController.HORIZONTAL_TRIGGER_VP ? 'switch_next_tab' : 'none');
    }
    return this.axisLock === 'vertical' && this.isPullingTowardSwitcher(this.rawOffsetY) && Math.abs(this.rawOffsetY) >= GestureController.VERTICAL_TRIGGER_VP
      ? 'open_tab_switcher' : 'none';
  }
}

import { BrowserTab, ToolbarPosition } from '../model/BrowserTypes';

export type ToolbarGestureAction = 'none' | 'switch_prev_tab' | 'switch_next_tab' | 'open_tab_switcher' | 'collapse_toolbar';
export type VerticalGestureIntent = 'none' | 'open_tab_switcher' | 'collapse_toolbar';
type GestureAxisLock = 'none' | 'horizontal' | 'vertical';
interface ToolbarGestureResult { action: ToolbarGestureAction; dragOffsetX: number; dragOffsetY: number; }

const TOOLBAR_MAX_DRAG_OFFSET_VP: number = 72;
const HORIZONTAL_TAB_SWITCH_THRESHOLD_VP: number = 56;
const VERTICAL_SWITCHER_THRESHOLD_VP: number = 40;
const VERTICAL_COLLAPSE_THRESHOLD_VP: number = 32;
const GESTURE_AXIS_LOCK_THRESHOLD_VP: number = 8;
const VERTICAL_FLICK_MIN_OFFSET_VP: number = 20;
const VERTICAL_COLLAPSE_FLICK_MIN_OFFSET_VP: number = 14;
const VERTICAL_FLICK_MIN_VELOCITY: number = 420;
const VERTICAL_COLLAPSE_FLICK_MIN_VELOCITY: number = 360;

const HORIZONTAL_LOCK_BIAS: number = 1.15;
const RUBBER_BAND_LINEAR_KNEE_RATIO: number = 0.35;
const OPPOSITE_VERTICAL_MAX_OFFSET_VP: number = 14;
const COLLAPSE_VERTICAL_MAX_OFFSET_VP: number = 48;

function applyRubberBand(rawOffset: number, maxOffset: number = TOOLBAR_MAX_DRAG_OFFSET_VP): number {
  if (!Number.isFinite(rawOffset) || !Number.isFinite(maxOffset) || maxOffset <= 0 || rawOffset === 0) { return 0; }
  const absVal = Math.abs(rawOffset);
  const knee = maxOffset * RUBBER_BAND_LINEAR_KNEE_RATIO;
  if (absVal <= knee) { return rawOffset; }
  const rem = maxOffset - knee;
  const over = absVal - knee;
  return (rawOffset > 0 ? 1 : -1) * Math.min(maxOffset, knee + (rem * over) / (over + rem));
}

export class GestureController {
  private toolbarPosition: ToolbarPosition;
  private axisLock: GestureAxisLock = 'none';
  private tracking: boolean = false;
  private rawOffsetX: number = 0; private rawOffsetY: number = 0;
  private dragOffsetX: number = 0; private dragOffsetY: number = 0;

  constructor(toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM) { this.toolbarPosition = toolbarPosition; }

  public static findAdjacentTabId(tabs: BrowserTab[], activeTabId: string, delta: number): string {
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

  public getAxisLock(): GestureAxisLock { return this.axisLock; }
  public getVerticalIntent(): VerticalGestureIntent {
    if (!this.tracking || this.axisLock !== 'vertical') { return 'none'; }
    if (this.isPullingTowardSwitcher(this.rawOffsetY)) { return 'open_tab_switcher'; }
    if (this.isPullingTowardCollapse(this.rawOffsetY)) { return 'collapse_toolbar'; }
    return 'none';
  }
  public reset(): void { this.axisLock = 'none'; this.tracking = false; this.rawOffsetX = 0; this.rawOffsetY = 0; this.dragOffsetX = 0; this.dragOffsetY = 0; }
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
      const absX = Math.abs(this.rawOffsetX); const absY = Math.abs(this.rawOffsetY); const lock = GESTURE_AXIS_LOCK_THRESHOLD_VP;
      const hasVerticalIntent = this.isPullingTowardSwitcher(this.rawOffsetY) || this.isPullingTowardCollapse(this.rawOffsetY);
      if (absX >= lock && (!hasVerticalIntent || absX >= absY * HORIZONTAL_LOCK_BIAS)) { this.axisLock = 'horizontal'; }
      else if (absY >= lock) { this.axisLock = 'vertical'; } else if (absX >= lock) { this.axisLock = 'horizontal'; }
    }
    this.dragOffsetX = this.axisLock === 'horizontal' ? applyRubberBand(this.rawOffsetX, TOOLBAR_MAX_DRAG_OFFSET_VP) : 0;
    const verticalMax = this.isPullingTowardSwitcher(this.rawOffsetY)
      ? TOOLBAR_MAX_DRAG_OFFSET_VP
      : (this.isPullingTowardCollapse(this.rawOffsetY) ? COLLAPSE_VERTICAL_MAX_OFFSET_VP : OPPOSITE_VERTICAL_MAX_OFFSET_VP);
    this.dragOffsetY = this.axisLock === 'vertical' ? applyRubberBand(this.rawOffsetY, verticalMax) : 0;
    return { action: 'none', dragOffsetX: this.dragOffsetX, dragOffsetY: this.dragOffsetY };
  }
  public onPanEnd(offsetX?: number, offsetY?: number, toolbarPosition?: ToolbarPosition, velocityY?: number): ToolbarGestureResult {
    if (toolbarPosition !== undefined) { this.toolbarPosition = toolbarPosition; }
    if (offsetX !== undefined && offsetY !== undefined) { this.onPanUpdate(offsetX, offsetY, this.toolbarPosition); }
    let action = this.evaluateAction();
    if (action === 'none' && this.axisLock === 'vertical' && velocityY !== undefined && Number.isFinite(velocityY)) {
      if (this.isPullingTowardSwitcher(this.rawOffsetY)) {
        const fastToward = this.toolbarPosition === ToolbarPosition.TOP
          ? velocityY >= VERTICAL_FLICK_MIN_VELOCITY
          : velocityY <= -VERTICAL_FLICK_MIN_VELOCITY;
        if (Math.abs(this.rawOffsetY) >= VERTICAL_FLICK_MIN_OFFSET_VP && fastToward) {
          action = 'open_tab_switcher';
        }
      } else if (this.isPullingTowardCollapse(this.rawOffsetY)) {
        if (this.rawOffsetY >= VERTICAL_COLLAPSE_FLICK_MIN_OFFSET_VP && velocityY >= VERTICAL_COLLAPSE_FLICK_MIN_VELOCITY) {
          action = 'collapse_toolbar';
        }
      }
    }
    this.reset();
    return { action: action, dragOffsetX: 0, dragOffsetY: 0 };
  }
  public getTriggerProgress(): number {
    if (!this.tracking || this.axisLock === 'none') { return 0; }
    if (this.axisLock === 'horizontal') { return Math.min(1, Math.abs(this.rawOffsetX) / HORIZONTAL_TAB_SWITCH_THRESHOLD_VP); }
    if (this.isPullingTowardSwitcher(this.rawOffsetY)) {
      return Math.min(1, Math.abs(this.rawOffsetY) / VERTICAL_SWITCHER_THRESHOLD_VP);
    }
    if (this.isPullingTowardCollapse(this.rawOffsetY)) {
      return Math.min(1, Math.abs(this.rawOffsetY) / VERTICAL_COLLAPSE_THRESHOLD_VP);
    }
    return 0;
  }
  private isPullingTowardSwitcher(offsetY: number): boolean { return this.toolbarPosition === ToolbarPosition.TOP ? offsetY > 0 : offsetY < 0; }
  private isPullingTowardCollapse(offsetY: number): boolean { return this.toolbarPosition === ToolbarPosition.BOTTOM && offsetY > 0; }
  private evaluateAction(): ToolbarGestureAction {
    if (this.axisLock === 'horizontal') {
      return this.rawOffsetX >= HORIZONTAL_TAB_SWITCH_THRESHOLD_VP ? 'switch_prev_tab'
        : (this.rawOffsetX <= -HORIZONTAL_TAB_SWITCH_THRESHOLD_VP ? 'switch_next_tab' : 'none');
    }
    if (this.axisLock === 'vertical') {
      if (this.isPullingTowardSwitcher(this.rawOffsetY) && Math.abs(this.rawOffsetY) >= VERTICAL_SWITCHER_THRESHOLD_VP) {
        return 'open_tab_switcher';
      }
      if (this.isPullingTowardCollapse(this.rawOffsetY) && this.rawOffsetY >= VERTICAL_COLLAPSE_THRESHOLD_VP) {
        return 'collapse_toolbar';
      }
    }
    return 'none';
  }
}

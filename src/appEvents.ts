import { storage } from './storage';

export type AppEventType = 'started' | 'relaunched' | 'opened' | 'closed' | 'foreground' | 'background';

export interface AppEvent {
  type: AppEventType;
  time: number;
}

const EVENTS_KEY = 'app-events';

export function getAppEvents(): AppEvent[] {
  const stored = storage.getString(EVENTS_KEY);
  if (!stored) return [];
  return JSON.parse(stored);
}

export function saveAppEvent(type: AppEventType) {
  const events = getAppEvents();
  events.push({ type, time: Date.now() });
  storage.set(EVENTS_KEY, JSON.stringify(events));
}

export function clearAppEvents() {
  storage.delete(EVENTS_KEY);
}

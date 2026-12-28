import { storage } from './storage';

export interface TrackingSettings {
  isShortInterval: boolean;
  isStopDetectionEnabled: boolean;
}

const SHORT_INTERVAL_KEY = 'is-short-interval';
const STOP_DETECTION_KEY = 'is-stop-detection-enabled';

export function getSettings(): TrackingSettings {
  return {
    isShortInterval: storage.getBoolean(SHORT_INTERVAL_KEY) ?? true,
    isStopDetectionEnabled: storage.getBoolean(STOP_DETECTION_KEY) ?? false,
  };
}

export function saveSettings(settings: TrackingSettings) {
  storage.set(SHORT_INTERVAL_KEY, settings.isShortInterval);
  storage.set(STOP_DETECTION_KEY, settings.isStopDetectionEnabled);
}

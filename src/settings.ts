import { Platform } from 'react-native';

import { storage } from './storage';

export interface TrackingSettings {
  isShortInterval: boolean;
  isStopDetectionEnabled: boolean;
  isAlwaysPermission: boolean;
}

const SHORT_INTERVAL_KEY = 'is-short-interval';
const STOP_DETECTION_KEY = 'is-stop-detection-enabled';
const ALWAYS_PERMISSION_KEY = 'is-always-permission';

export function getSettings(): TrackingSettings {
  return {
    isShortInterval: storage.getBoolean(SHORT_INTERVAL_KEY) ?? true,
    isStopDetectionEnabled: storage.getBoolean(STOP_DETECTION_KEY) ?? false,
    isAlwaysPermission: storage.getBoolean(ALWAYS_PERMISSION_KEY) ?? Platform.OS === 'ios',
  };
}

export function saveSettings(settings: TrackingSettings) {
  storage.set(SHORT_INTERVAL_KEY, settings.isShortInterval);
  storage.set(STOP_DETECTION_KEY, settings.isStopDetectionEnabled);
  storage.set(ALWAYS_PERMISSION_KEY, settings.isAlwaysPermission);
}

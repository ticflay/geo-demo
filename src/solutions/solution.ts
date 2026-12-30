import { TrackingSettings } from '../settings';

export interface Position {
  id: string;
  time: number;
  latitude: number;
  longitude: number;
  accuracy: number;
}

export interface TrackingSolution {
  name: string;
  isLibrarySettingsVisible: boolean;
  prepare: (settings: TrackingSettings) => Promise<boolean>;
  start: (settings: TrackingSettings) => Promise<void>;
  stop: () => Promise<void>;
  release: () => void;
  getPositions: () => Promise<Position[]>;
  clearPositions: () => Promise<void>;
  getPermissionLabel: () => Promise<string>;
  onNewPosition: (callback: () => void) => () => void;
}

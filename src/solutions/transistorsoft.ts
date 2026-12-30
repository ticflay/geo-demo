import { Platform } from 'react-native';
import BackgroundGeolocation, { Config, Location } from 'react-native-background-geolocation';

import { TrackingSettings } from '../settings';
import { Position, TrackingSolution } from './solution';

const SHORT_INTERVAL_MS = 10 * 1000;
const LONG_INTERVAL_MS = 150 * 1000;
const SHORT_DISTANCE_METERS = 50;
const LONG_DISTANCE_METERS = 500;

function buildConfig({ isShortInterval, isStopDetectionEnabled, isAlwaysPermission }: TrackingSettings): Config {
  const isAndroid = Platform.OS === 'android';
  const interval = isShortInterval ? SHORT_INTERVAL_MS : LONG_INTERVAL_MS;
  const distance = isShortInterval ? SHORT_DISTANCE_METERS : LONG_DISTANCE_METERS;

  const platformGeolocation = isAndroid
    ? {
        distanceFilter: 0,
        locationUpdateInterval: interval,
        fastestLocationUpdateInterval: interval,
        allowIdenticalLocations: true,
      }
    : { distanceFilter: distance, showsBackgroundLocationIndicator: true };

  return {
    geolocation: {
      ...platformGeolocation,
      desiredAccuracy: BackgroundGeolocation.DesiredAccuracy.High,
      disableElasticity: true,
      locationAuthorizationRequest: isAlwaysPermission ? 'Always' : 'WhenInUse',
    },
    activity: {
      disableStopDetection: !isStopDetectionEnabled,
    },
    app: {
      stopOnTerminate: false,
      startOnBoot: false,
      ...(isAndroid && {
        notification: {
          title: 'Rastreio ativo',
          text: 'A localização está sendo registrada neste aparelho',
        },
      }),
    },
    persistence: {
      maxDaysToPersist: 3,
      locationsOrderDirection: 'ASC',
    },
    logger: {
      debug: false,
      logLevel: BackgroundGeolocation.LogLevel.Debug,
    },
  };
}

function toPosition(location: Location): Position {
  return {
    id: location.uuid,
    time: new Date(location.timestamp).getTime(),
    latitude: location.coords.latitude,
    longitude: location.coords.longitude,
    accuracy: location.coords.accuracy,
  };
}

async function prepare(settings: TrackingSettings) {
  const state = await BackgroundGeolocation.ready(buildConfig(settings));
  return state.enabled;
}

async function start(settings: TrackingSettings) {
  await BackgroundGeolocation.setConfig(buildConfig(settings));
  await BackgroundGeolocation.start();
  await BackgroundGeolocation.changePace(true);
}

async function getPermissionLabel() {
  const { status } = await BackgroundGeolocation.getProviderState();
  if (status === BackgroundGeolocation.AuthorizationStatus.Always) return 'O tempo todo';
  if (status === BackgroundGeolocation.AuthorizationStatus.WhenInUse) return 'Durante o uso';
  return 'Sem permissão';
}

async function stop() {
  await BackgroundGeolocation.stop();
}

async function getPositions(): Promise<Position[]> {
  const locations = await BackgroundGeolocation.getLocations();
  return locations.map((location) => toPosition(location as Location));
}

async function clearPositions() {
  await BackgroundGeolocation.destroyLocations();
}

function onNewPosition(callback: () => void) {
  const subscription = BackgroundGeolocation.onLocation(callback, (error) =>
    console.log('[geo-demo] erro de captura', error),
  );
  return () => subscription.remove();
}

export const transistorsoft: TrackingSolution = {
  name: 'Transistorsoft',
  isLibrarySettingsVisible: true,
  prepare,
  start,
  stop,
  release: () => undefined,
  getPositions,
  clearPositions,
  getPermissionLabel,
  onNewPosition,
};

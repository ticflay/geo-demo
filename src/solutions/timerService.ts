import { AppState, PermissionsAndroid, Platform } from 'react-native';
import NetInfo from '@react-native-community/netinfo';
import BackgroundService from 'react-native-background-actions';
import Geolocation from 'react-native-geolocation-service';

import { TrackingSettings } from '../settings';
import { storage } from '../storage';
import { Position, TrackingSolution } from './solution';

const SHORT_INTERVAL_MS = 10 * 1000;
const LONG_INTERVAL_MS = 150 * 1000;
const SCREEN_INTERVAL_MS = 240 * 1000;
const BATCH_SIZE = 5;
const MAX_POSITIONS_PER_REQUEST = 100;
const SERVER_URL = Platform.OS === 'android' ? 'http://10.0.2.2:8099' : 'http://localhost:8099';

const REQUESTED_KEY = 'is-tracking-requested';
const POSITION_PREFIX = 'position-';

const listeners = new Set<() => void>();
let screenTimer: ReturnType<typeof setInterval> | undefined;
let currentRun = 0;

const sleep = (time: number) => new Promise<void>((resolve) => setTimeout(resolve, time));

async function requestPermission() {
  if (Platform.OS === 'android') {
    const result = await PermissionsAndroid.request(PermissionsAndroid.PERMISSIONS.ACCESS_FINE_LOCATION);
    if (result !== PermissionsAndroid.RESULTS.GRANTED) throw new Error('Permissão de localização não concedida');
    return;
  }

  const result = await Geolocation.requestAuthorization('always');
  if (result !== 'granted') throw new Error('Permissão de localização não concedida');
}

function readPosition(): Promise<Position> {
  return new Promise((resolve, reject) => {
    Geolocation.getCurrentPosition(
      ({ coords, timestamp }) => {
        const time = Math.round(timestamp);
        resolve({
          id: String(time),
          time,
          latitude: coords.latitude,
          longitude: coords.longitude,
          accuracy: coords.accuracy,
        });
      },
      (error) => reject(new Error(error.message)),
      {
        accuracy: { android: 'high', ios: 'best' },
        enableHighAccuracy: true,
        timeout: 15000,
        maximumAge: 0,
        distanceFilter: 0,
        forceRequestLocation: true,
      },
    );
  });
}

function savePosition({ time, latitude, longitude, accuracy }: Position) {
  storage.set(
    `${POSITION_PREFIX}${time}`,
    JSON.stringify({ coords: { latitude, longitude, accuracy }, timestamp: time }),
  );
  listeners.forEach((listener) => listener());
}

async function capture() {
  const position = await readPosition();
  savePosition(position);
  return position;
}

async function send(positions: Position[]) {
  const response = await fetch(SERVER_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ positions }),
  });
  if (!response.ok) throw new Error(`Servidor respondeu ${response.status}`);
}

async function hasInternet() {
  const { isConnected, isInternetReachable } = await NetInfo.fetch();
  return Boolean(isConnected && isInternetReachable);
}

async function runService(run: number, interval: number) {
  let buffer: Position[] = [];
  let capturesSinceSend = 0;

  do {
    try {
      await sleep(interval);
      buffer.push(await capture());
      capturesSinceSend += 1;
      if (capturesSinceSend < BATCH_SIZE) continue;

      capturesSinceSend = 0;
      if (!(await hasInternet())) continue;
      await send(buffer.slice(0, MAX_POSITIONS_PER_REQUEST));
      buffer = buffer.slice(MAX_POSITIONS_PER_REQUEST);
    } catch (error) {
      console.log('[geo-demo] falha no servico', String(error));
    }
  } while (run === currentRun);
}

async function captureFromScreen({ isShortInterval }: TrackingSettings) {
  await requestPermission();
  const position = await capture();
  await send([position]).catch((error) => console.log('[geo-demo] falha no envio', String(error)));

  if (BackgroundService.isRunning() || AppState.currentState !== 'active') return;

  currentRun += 1;
  const run = currentRun;
  await BackgroundService.start(() => runService(run, isShortInterval ? SHORT_INTERVAL_MS : LONG_INTERVAL_MS), {
    taskName: 'Rastreio',
    taskTitle: 'Rastreio ativo',
    taskDesc: 'A localização está sendo registrada neste aparelho',
    taskIcon: { name: 'ic_launcher', type: 'mipmap' },
  });
}

function release() {
  clearInterval(screenTimer);
}

async function start(settings: TrackingSettings) {
  await captureFromScreen(settings);
  storage.set(REQUESTED_KEY, true);
  release();
  screenTimer = setInterval(() => {
    captureFromScreen(settings).catch((error) => console.log('[geo-demo] falha na tela', String(error)));
  }, SCREEN_INTERVAL_MS);
}

async function prepare(settings: TrackingSettings) {
  const isRequested = storage.getBoolean(REQUESTED_KEY) ?? false;
  if (isRequested) await start(settings);
  return isRequested;
}

async function stop() {
  storage.set(REQUESTED_KEY, false);
  release();
  currentRun += 1;
  await BackgroundService.stop();
}

async function getPositions(): Promise<Position[]> {
  return storage
    .getAllKeys()
    .filter((key) => key.startsWith(POSITION_PREFIX))
    .map((key) => {
      const { coords, timestamp } = JSON.parse(storage.getString(key) ?? '{}');
      return { id: key, time: timestamp, ...coords };
    });
}

async function clearPositions() {
  storage
    .getAllKeys()
    .filter((key) => key.startsWith(POSITION_PREFIX))
    .forEach((key) => storage.delete(key));
}

async function getPermissionLabel() {
  if (Platform.OS === 'ios') return 'Sempre';
  const isGranted = await PermissionsAndroid.check(PermissionsAndroid.PERMISSIONS.ACCESS_FINE_LOCATION);
  return isGranted ? 'Durante o uso' : 'Sem permissão';
}

function onNewPosition(callback: () => void) {
  listeners.add(callback);
  return () => {
    listeners.delete(callback);
  };
}

export const timerService: TrackingSolution = {
  name: 'Serviço com timer',
  isLibrarySettingsVisible: false,
  prepare,
  start,
  stop,
  release,
  getPositions,
  clearPositions,
  getPermissionLabel,
  onNewPosition,
};

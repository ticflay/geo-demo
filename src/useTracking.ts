import { useCallback, useEffect, useMemo, useState } from 'react';
import { AppState, Platform, Settings } from 'react-native';

import { AppEvent, clearAppEvents, getAppEvents, saveAppEvent } from './appEvents';
import { buildReport, buildTimeline } from './report';
import { getSettings, saveSettings, TrackingSettings } from './settings';
import { Position } from './solutions/solution';
import { solution } from './tracking';

const isAutoStart = Platform.OS === 'ios' && Boolean(Settings.get('autostart'));

export function useTracking() {
  const [isTracking, setIsTracking] = useState(false);
  const [settings, setSettings] = useState(getSettings);
  const [positions, setPositions] = useState<Position[]>([]);
  const [events, setEvents] = useState<AppEvent[]>([]);
  const [permissionLabel, setPermissionLabel] = useState('');
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const reload = useCallback(async () => {
    setPermissionLabel(await solution.getPermissionLabel());
    setPositions(await solution.getPositions());
    setEvents(getAppEvents());
  }, []);

  const run = useCallback(
    async (action: () => Promise<void>) => {
      try {
        setErrorMessage(null);
        await action();
        await reload();
      } catch (error) {
        setErrorMessage(error instanceof Error ? error.message : String(error));
      }
    },
    [reload],
  );

  const start = useCallback(
    () =>
      run(async () => {
        await solution.start(settings);
        setIsTracking(true);
      }),
    [run, settings],
  );

  const stop = useCallback(
    () =>
      run(async () => {
        await solution.stop();
        setIsTracking(false);
      }),
    [run],
  );

  const clear = useCallback(
    () =>
      run(async () => {
        await solution.clearPositions();
        clearAppEvents();
      }),
    [run],
  );

  const changeSettings = useCallback((next: TrackingSettings) => {
    saveSettings(next);
    setSettings(next);
  }, []);

  useEffect(() => {
    const removeListener = solution.onNewPosition(reload);

    run(async () => {
      const initialSettings = getSettings();
      const isRelaunchedInBackground = Platform.OS === 'ios' && AppState.currentState === 'background';
      saveAppEvent(isRelaunchedInBackground ? 'relaunched' : 'opened');
      const isAlreadyTracking = await solution.prepare(initialSettings);
      setIsTracking(isAlreadyTracking);

      if (isAutoStart && !isAlreadyTracking) {
        await solution.start(initialSettings);
        setIsTracking(true);
      }
    });

    const subscription = AppState.addEventListener('change', (nextState) => {
      if (nextState === 'active') {
        saveAppEvent('foreground');
        reload();
      }
      if (nextState === 'background') saveAppEvent('background');
    });

    return () => {
      saveAppEvent('closed');
      subscription.remove();
      removeListener();
      solution.release();
    };
  }, [reload, run]);

  const timeline = useMemo(() => buildTimeline(positions, events), [positions, events]);
  const report = useMemo(() => buildReport(timeline), [timeline]);

  useEffect(() => {
    console.log('[geo-demo] relatorio', JSON.stringify(report));
  }, [report]);

  return { isTracking, settings, permissionLabel, timeline, report, errorMessage, start, stop, clear, changeSettings };
}

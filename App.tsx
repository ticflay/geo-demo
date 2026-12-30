import { FlatList, Platform, Pressable, StatusBar, StyleSheet, Switch, Text, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';

import { AppEventType } from './src/appEvents';
import { AppStatus, TimelineItem } from './src/report';
import { solution } from './src/tracking';
import { useTracking } from './src/useTracking';

const STATUS_LABEL: Record<AppStatus, string> = {
  open: 'Aberto',
  background: 'Minimizado',
  closed: 'Fechado',
  relaunched: 'Reaberto pelo sistema',
};

const STATUS_COLOR: Record<AppStatus, string> = {
  open: '#2563EB',
  background: '#B45309',
  closed: '#B91C1C',
  relaunched: '#7C3AED',
};

const EVENT_LABEL: Record<AppEventType, string> = {
  opened: 'App aberto',
  foreground: 'Voltou para a tela',
  background: 'App minimizado',
  closed: 'App fechado',
  relaunched: 'Reaberto pelo sistema, sem tela',
};

const STATUS_ORDER: AppStatus[] = ['open', 'background', 'closed', 'relaunched'];

function formatTime(time: number) {
  const date = new Date(time);
  return [date.getHours(), date.getMinutes(), date.getSeconds()].map((part) => String(part).padStart(2, '0')).join(':');
}

function formatDuration(seconds: number) {
  if (seconds < 60) return `${seconds} s`;
  return `${Math.floor(seconds / 60)} min ${seconds % 60} s`;
}

function TimelineRow({ item }: { item: TimelineItem }) {
  if (item.kind === 'event') {
    return (
      <View style={styles.eventRow}>
        <Text style={styles.eventText}>
          {formatTime(item.time)} · {EVENT_LABEL[item.event.type]}
        </Text>
      </View>
    );
  }

  return (
    <View style={styles.positionRow}>
      <View style={[styles.statusBar, { backgroundColor: STATUS_COLOR[item.status] }]} />
      <View style={styles.positionInfo}>
        <Text style={styles.positionTime}>{formatTime(item.time)}</Text>
        <Text style={styles.muted}>
          {item.position.latitude.toFixed(5)}, {item.position.longitude.toFixed(5)} · ±
          {Math.round(item.position.accuracy)} m
        </Text>
      </View>
      <Text style={styles.positionGap}>+{formatDuration(item.secondsSincePrevious)}</Text>
    </View>
  );
}

function TrackingScreen() {
  const { isTracking, settings, permissionLabel, timeline, report, errorMessage, start, stop, clear, changeSettings } =
    useTracking();

  return (
    <SafeAreaView style={styles.screen}>
      <FlatList
        data={timeline}
        keyExtractor={(item) => item.key}
        renderItem={({ item }) => <TimelineRow item={item} />}
        contentContainerStyle={styles.content}
        ListHeaderComponent={
          <View style={styles.header}>
            <Text style={styles.title}>Teste de rastreio</Text>
            <Text style={styles.muted}>{isTracking ? 'Rastreio ativo' : 'Rastreio parado'}</Text>
            <Text style={styles.muted}>Solução: {solution.name}</Text>
            <Text style={styles.muted}>Permissão de localização: {permissionLabel}</Text>

            <Pressable
              testID="toggle-tracking"
              accessibilityRole="button"
              style={[styles.button, isTracking && styles.buttonStop]}
              onPress={isTracking ? stop : start}
            >
              <Text style={styles.buttonText}>{isTracking ? 'Parar rastreio' : 'Iniciar rastreio'}</Text>
            </Pressable>

            {errorMessage && <Text style={styles.error}>{errorMessage}</Text>}

            <View style={styles.setting}>
              <Text style={styles.settingLabel}>Captura rápida, para testar</Text>
              <Switch
                testID="toggle-short-interval"
                value={settings.isShortInterval}
                disabled={isTracking}
                onValueChange={(isShortInterval) => changeSettings({ ...settings, isShortInterval })}
              />
            </View>
            {solution.isLibrarySettingsVisible && (
              <View style={styles.setting}>
                <Text style={styles.settingLabel}>Desligar o GPS quando parado</Text>
                <Switch
                  value={settings.isStopDetectionEnabled}
                  disabled={isTracking}
                  onValueChange={(isStopDetectionEnabled) => changeSettings({ ...settings, isStopDetectionEnabled })}
                />
              </View>
            )}

            {solution.isLibrarySettingsVisible && Platform.OS === 'android' && (
              <View style={styles.setting}>
                <Text style={styles.settingLabel}>Pedir permissão o tempo todo</Text>
                <Switch
                  testID="toggle-always-permission"
                  value={settings.isAlwaysPermission}
                  disabled={isTracking}
                  onValueChange={(isAlwaysPermission) => changeSettings({ ...settings, isAlwaysPermission })}
                />
              </View>
            )}

            <View style={styles.summary}>
              <Text style={styles.summaryTitle}>{report.total} posições</Text>
              {STATUS_ORDER.map((status) => (
                <View key={status} style={styles.summaryRow}>
                  <Text style={{ color: STATUS_COLOR[status] }}>{STATUS_LABEL[status]}</Text>
                  <Text style={styles.summaryValue}>{report.countByStatus[status]}</Text>
                </View>
              ))}
              <View style={styles.summaryRow}>
                <Text style={styles.settingLabel}>Maior intervalo sem posição</Text>
                <Text style={styles.summaryValue}>
                  {report.biggestGap ? formatDuration(report.biggestGap.seconds) : '-'}
                </Text>
              </View>
              {report.biggestGap && (
                <Text style={styles.muted}>
                  Das {formatTime(report.biggestGap.from)} às {formatTime(report.biggestGap.to)}
                </Text>
              )}
            </View>

            <Pressable accessibilityRole="button" onPress={clear} disabled={isTracking} style={styles.clear}>
              <Text style={[styles.clearText, isTracking && styles.disabledText]}>Limpar histórico</Text>
            </Pressable>
          </View>
        }
      />
    </SafeAreaView>
  );
}

export default function App() {
  return (
    <SafeAreaProvider>
      <StatusBar barStyle="dark-content" />
      <TrackingScreen />
    </SafeAreaProvider>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#FFFFFF' },
  content: { padding: 20 },
  header: { gap: 12, paddingBottom: 12 },
  title: { fontSize: 26, fontWeight: '700', color: '#111827' },
  muted: { fontSize: 13, color: '#6B7280' },
  button: { backgroundColor: '#111827', borderRadius: 10, paddingVertical: 14, alignItems: 'center' },
  buttonStop: { backgroundColor: '#B91C1C' },
  buttonText: { color: '#FFFFFF', fontSize: 16, fontWeight: '600' },
  error: { color: '#B91C1C', fontSize: 14 },
  setting: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
  settingLabel: { fontSize: 15, color: '#374151', flexShrink: 1 },
  summary: { borderWidth: 1, borderColor: '#E5E7EB', borderRadius: 10, padding: 14, gap: 6 },
  summaryTitle: { fontSize: 18, fontWeight: '700', color: '#111827' },
  summaryRow: { flexDirection: 'row', justifyContent: 'space-between' },
  summaryValue: { fontSize: 15, fontWeight: '600', color: '#111827' },
  clear: { alignSelf: 'flex-start', paddingVertical: 8 },
  clearText: { fontSize: 15, color: '#2563EB' },
  disabledText: { color: '#9CA3AF' },
  eventRow: { paddingVertical: 10 },
  eventText: { fontSize: 13, fontWeight: '600', color: '#374151' },
  positionRow: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 8 },
  statusBar: { width: 4, alignSelf: 'stretch', borderRadius: 2 },
  positionInfo: { flex: 1 },
  positionTime: { fontSize: 15, color: '#111827' },
  positionGap: { fontSize: 13, color: '#374151' },
});

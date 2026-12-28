import { AppEvent, AppEventType } from './appEvents';
import { Position } from './tracking';

export type AppStatus = 'open' | 'background' | 'closed' | 'relaunched';

export interface Gap {
  seconds: number;
  from: number;
  to: number;
}

export interface Report {
  total: number;
  countByStatus: Record<AppStatus, number>;
  biggestGap: Gap | null;
}

export type TimelineItem =
  | { kind: 'position'; key: string; time: number; position: Position; status: AppStatus; secondsSincePrevious: number }
  | { kind: 'event'; key: string; time: number; event: AppEvent };

const STATUS_BY_EVENT: Record<AppEventType, AppStatus> = {
  started: 'open',
  opened: 'open',
  foreground: 'open',
  background: 'background',
  closed: 'closed',
  relaunched: 'relaunched',
};

function getStatusAt(time: number, events: AppEvent[]): AppStatus {
  const lastEvent = events.filter((event) => event.time <= time).pop();
  return lastEvent ? STATUS_BY_EVENT[lastEvent.type] : 'open';
}

export function buildTimeline(positions: Position[], events: AppEvent[]): TimelineItem[] {
  const sorted = [...positions].sort((a, b) => a.time - b.time);

  const positionItems = sorted.map((position, index): TimelineItem => {
    const previous = sorted[index - 1];
    return {
      kind: 'position',
      key: position.id,
      time: position.time,
      position,
      status: getStatusAt(position.time, events),
      secondsSincePrevious: previous ? Math.round((position.time - previous.time) / 1000) : 0,
    };
  });

  const eventItems = events.map(
    (event, index): TimelineItem => ({ kind: 'event', key: `event-${index}`, time: event.time, event }),
  );

  return [...positionItems, ...eventItems].sort((a, b) => b.time - a.time);
}

export function buildReport(timeline: TimelineItem[]): Report {
  const report: Report = {
    total: 0,
    countByStatus: { open: 0, background: 0, closed: 0, relaunched: 0 },
    biggestGap: null,
  };

  for (const item of timeline) {
    if (item.kind !== 'position') continue;
    report.total += 1;
    report.countByStatus[item.status] += 1;
    if (item.secondsSincePrevious > (report.biggestGap?.seconds ?? 0)) {
      report.biggestGap = {
        seconds: item.secondsSincePrevious,
        from: item.time - item.secondsSincePrevious * 1000,
        to: item.time,
      };
    }
  }

  return report;
}

import json
import pathlib
import re
import sqlite3
import sys
from datetime import datetime, timedelta, timezone

out = pathlib.Path(sys.argv[1])
steps = [line.split(" ", 1) for line in (out / "etapas.txt").read_text().splitlines()]
steps = [(int(time), name.strip()) for time, name in steps]


def find_times(value):
    if isinstance(value, dict):
        coords = value.get("coords")
        timestamp = value.get("timestamp")
        if isinstance(coords, dict) and timestamp:
            return [timestamp]
    return []


def to_epoch(timestamp):
    if isinstance(timestamp, (int, float)):
        return timestamp / 1000 if timestamp > 1e11 else timestamp
    return datetime.fromisoformat(timestamp.replace("Z", "+00:00")).timestamp()


def format_time(epoch):
    return datetime.fromtimestamp(epoch, timezone(timedelta(hours=-3))).strftime("%H:%M:%S")


times = set()
for path in out.rglob("*"):
    if not path.is_file() or path.read_bytes()[:15] != b"SQLite format 3":
        continue
    database = sqlite3.connect(path)
    tables = [row[0] for row in database.execute("select name from sqlite_master where type='table'")]
    print(path.name, tables)
    for table in tables:
        for row in database.execute(f'select * from "{table}"'):
            for column in row:
                try:
                    times.update(to_epoch(t) for t in find_times(json.loads(column)))
                except (TypeError, ValueError):
                    continue

for path in out.rglob("mmkv/geo-demo"):
    stored = re.findall(rb'\{"coords":\{[^{}]*\},"timestamp":(\d+)\}', path.read_bytes())
    times.update(to_epoch(int(timestamp)) for timestamp in stored)

server_log = out / "servidor.jsonl"
received = set()
if server_log.exists():
    for line in server_log.read_text().splitlines():
        received.update(to_epoch(timestamp) for timestamp in json.loads(line)["times"])

times = sorted(times)
print(f"\n{len(times)} posicoes salvas")
if received:
    print(f"{len(received)} posicoes recebidas no servidor")
for index, (start, name) in enumerate(steps[:-1]):
    end = steps[index + 1][0]
    inside = [t for t in times if start <= t < end]
    marks = [start, *inside, end]
    gap = max(b - a for a, b in zip(marks, marks[1:]))
    sent = f" | {sum(start <= t < end for t in received)} no servidor" if received else ""
    print(f"{name:26} {end - start:4d} s | {len(inside):4d} posicoes | maior intervalo {gap:.0f} s{sent}")
    if end - start < 3600:
        continue
    for hour_start in range(start, end, 3600):
        hour_end = min(hour_start + 3600, end)
        count = sum(hour_start <= t < hour_end for t in inside)
        print(f"    {format_time(hour_start)} ate {format_time(hour_end)} | {count:4d} posicoes")
    pauses = sorted(((b - a, a) for a, b in zip(marks, marks[1:]) if b - a > 60), reverse=True)
    print(f"    intervalos acima de 1 min: {len(pauses)}")
    for seconds, since in pauses[:10]:
        print(f"      {format_time(since)} | {seconds:.0f} s")

state = out / "estado.txt"
if state.exists():
    samples = [line.split() for line in state.read_text().splitlines()]
    processes = list(dict.fromkeys(sample[1] for sample in samples if len(sample) > 1))
    print(f"\n{len(samples)} verificacoes do app: {', '.join(processes)}")

import json
import pathlib
import sqlite3
import sys
from datetime import datetime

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

times = sorted(times)
print(f"\n{len(times)} posicoes salvas")
for index, (start, name) in enumerate(steps[:-1]):
    end = steps[index + 1][0]
    inside = [t for t in times if start <= t < end]
    marks = [start, *inside, end]
    gap = max(b - a for a, b in zip(marks, marks[1:]))
    print(f"{name:26} {end - start:4d} s | {len(inside):4d} posicoes | maior intervalo {gap:.0f} s")

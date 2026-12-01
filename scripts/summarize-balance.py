#!/usr/bin/env python3
"""Summarize benchmark JSONL without dropping failures (Python standard library)."""
import argparse
import collections
import json
import statistics
from pathlib import Path


def summarize(rows):
    groups = collections.defaultdict(list)
    for row in rows:
        groups[(row['mode'], row['policy'], row['shape'], row['level'])].append(row)
    stages = []
    for (mode, policy, shape, level), samples in sorted(groups.items()):
        stages.append(dict(mode=mode, policy=policy, shape=shape, level=level,
                           samples=len(samples), successes=sum(r['completed'] for r in samples),
                           median_remaining_s=statistics.median(r.get('remaining_s', 0) for r in samples),
                           median_progress_ratio=statistics.median(r['progress_m']/r['length_m'] for r in samples)))
    runs = collections.defaultdict(list)
    for row in rows:
        if row['mode'] in ('run', 'frozen'):
            runs[(row['mode'], row['policy'], row['seed'])].append(row)
    endings = collections.defaultdict(list)
    for (mode, policy, seed), samples in runs.items():
        won = [r for r in samples if r['completed']]
        comfortable_streak = 0
        for row in sorted(samples, key=lambda r: r['level']):
            if not row['completed'] or row.get('remaining_s', 0) < 6:
                break
            comfortable_streak += 1
        endings[(mode, policy)].append(dict(seed=seed, cleared_count=len(won),
            last_completed=max((r['level'] for r in won), default=0),
            failed_level=next((r['level'] for r in samples if not r['completed']), None),
            initial_comfortable_streak=comfortable_streak))
    sources = collections.defaultdict(lambda: dict(applied_delta_v=0.0, clipped_delta_v=0.0, cap_hits=0))
    for row in rows:
        for source, receipt in row.get('receipts', {}).items():
            for metric in sources[source]:
                sources[source][metric] += receipt.get(metric, 0)
    return dict(samples=len(rows), successes=sum(r['completed'] for r in rows),
        illegal_card_counts=sum(not r['legal_card_count'] for r in rows), stages=stages,
        runs=[dict(mode=mode, policy=policy, seeds=samples,
                   median_cleared=statistics.median(r['cleared_count'] for r in samples),
                   median_last_completed=statistics.median(r['last_completed'] for r in samples),
                   median_comfortable_streak=statistics.median(r['initial_comfortable_streak'] for r in samples))
              for (mode, policy), samples in sorted(endings.items())],
        diagnostics=dict(queue_peak=max((r.get('queue_peak', 0) for r in rows), default=0),
            wave_radius_clips=sum(r.get('wave_radius_clips', 0) for r in rows),
            debris_speed_clips=sum(r.get('debris_speed_clips', 0) for r in rows),
            diagnostic_samples=sum('debris_speed_clips' in r for r in rows),
            processed_waves=sum(r.get('processed_waves', 0) for r in rows)), sources=dict(sources))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('files', nargs='+', type=Path)
    args = parser.parse_args()
    result = {str(path): summarize([json.loads(line) for line in path.read_text().splitlines() if line])
              for path in args.files}
    print(json.dumps(result, ensure_ascii=False, indent=2))

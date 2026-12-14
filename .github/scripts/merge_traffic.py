#!/usr/bin/env python3
"""Merge freshly fetched traffic CSVs into the stored daily history.

Usage: merge_traffic.py <fetched_dir> <store_dir> [--max-age-days N]

For each metric (views, clones): union of rows by date. When a date is in
both files, keep the larger count and the larger uniques, because a day's
numbers only grow (a partial day or a truncated oldest day never overwrites a
complete one). Exits non-zero, writing nothing, if any stored date would be
lost. With --max-age-days, also exits non-zero (after writing) when the API
returned no views rows or the newest stored views day is older than N days,
so a silently broken collector raises the failure alert. Views only: clones
can be zero for days. Prints row counts only, never values: run logs are
public.
"""
import csv
import datetime as dt
import os
import sys

METRICS = ("views", "clones")


def read(path):
    rows = {}
    if not os.path.exists(path):
        return None, rows
    with open(path, newline="", encoding="utf-8") as fh:
        reader = csv.reader(fh)
        header = next(reader)
        for rec in reader:
            if rec:
                count, uniques = int(rec[1]), int(rec[2])
                old = rows.get(rec[0])
                # a date listed twice keeps the larger numbers, as in merge()
                rows[rec[0]] = (max(count, old[0]), max(uniques, old[1])) if old else (count, uniques)
    return header, rows


def write(path, header, rows):
    tmp = path + ".tmp"
    with open(tmp, "w", newline="\n", encoding="utf-8") as fh:
        fh.write(",".join(header) + "\n")
        for day in sorted(rows):
            fh.write("{},{},{}\n".format(day, *rows[day]))
    os.replace(tmp, path)


def merge(stored, fetched):
    merged = dict(stored)
    for day, (count, uniques) in fetched.items():
        old = merged.get(day)
        merged[day] = (max(count, old[0]), max(uniques, old[1])) if old else (count, uniques)
    return merged


def main():
    args = sys.argv[1:]
    max_age = None
    if "--max-age-days" in args:
        i = args.index("--max-age-days")
        max_age = int(args[i + 1])
        del args[i:i + 2]
    fetched_dir, store_dir = args
    fetched_views = 0
    plans = []
    for metric in METRICS:
        default_header = ["_date", "total_" + metric, "unique_" + metric]
        s_header, stored = read(os.path.join(store_dir, metric + ".csv"))
        _, fetched = read(os.path.join(fetched_dir, metric + ".csv"))
        merged = merge(stored, fetched)
        lost = set(stored) - set(merged)
        if lost:
            sys.exit("{}: {} stored dates would be lost; nothing written".format(metric, len(lost)))
        added = len(merged) - len(stored)
        changed = sum(1 for d in stored if merged[d] != stored[d])
        plans.append((metric, s_header or default_header, merged))
        if metric == "views":
            fetched_views = len(fetched)
            newest = max(merged) if merged else None
        print("{}: {} stored, {} fetched, {} added, {} updated, {} total".format(
            metric, len(stored), len(fetched), added, changed, len(merged)))
    os.makedirs(store_dir, exist_ok=True)
    for metric, header, merged in plans:
        write(os.path.join(store_dir, metric + ".csv"), header, merged)
    if max_age is not None:
        today = dt.datetime.now(dt.timezone.utc).date()
        if fetched_views == 0:
            sys.exit("Traffic API returned no views rows")
        age = (today - dt.date.fromisoformat(newest)).days
        if age > max_age:
            sys.exit("Newest stored views day is {} days old (limit {})".format(age, max_age))
        print("Freshness OK: newest views day is {} days old".format(age))


if __name__ == "__main__":
    main()

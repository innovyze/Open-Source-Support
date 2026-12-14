#!/usr/bin/env python3
"""Build the public statistics site from the private daily traffic history.

Usage: build_traffic_site.py <store_dir> <out_dir> [--today YYYY-MM-DD]

Copies .github/traffic-dashboard (minus tests/ and docs/) to <out_dir>, then
writes <out_dir>/data/weekly-views.csv and weekly-clones.csv:
  _date,total_<m>,unique_<m>
one row per complete Monday-to-Sunday week, _date being the Monday. Only
weeks that ended before --today (default: today UTC) are written, so daily
deploys never reveal a single day. "unique" is the sum of daily unique
visitors, as on the old page. Days with no stored row count as zero (the old
collector skipped zero-traffic days). Prints row counts only: run logs are
public. Fails if anything other than the weekly files and milestones.json
ends up in <out_dir>/data.
"""
import csv
import datetime as dt
import os
import shutil
import sys

SITE_SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "traffic-dashboard")
ALLOWED_DATA = {"weekly-views.csv", "weekly-clones.csv", "milestones.json"}

METRICS = ("views", "clones")


def read_daily(path):
    rows = {}
    with open(path, newline="", encoding="utf-8") as fh:
        reader = csv.reader(fh)
        next(reader)
        for rec in reader:
            if rec:
                rows[dt.date.fromisoformat(rec[0])] = (int(rec[1]), int(rec[2]))
    return rows


def weekly(daily, last_day):
    first = min(daily)
    monday = first - dt.timedelta(days=first.weekday())
    out = []
    while monday + dt.timedelta(days=6) <= last_day:
        days = [monday + dt.timedelta(days=i) for i in range(7)]
        out.append((monday.isoformat(),
                    sum(daily.get(d, (0, 0))[0] for d in days),
                    sum(daily.get(d, (0, 0))[1] for d in days)))
        monday += dt.timedelta(days=7)
    return out


def main():
    args = sys.argv[1:]
    today = dt.datetime.now(dt.timezone.utc).date()
    if "--today" in args:
        i = args.index("--today")
        today = dt.date.fromisoformat(args[i + 1])
        del args[i:i + 2]
    store_dir, out_dir = args
    last_day = today - dt.timedelta(days=1)
    if os.path.exists(out_dir):
        shutil.rmtree(out_dir)
    shutil.copytree(SITE_SRC, out_dir, ignore=shutil.ignore_patterns("tests", "docs"))
    data_dir = os.path.join(out_dir, "data")
    for metric in METRICS:
        daily = read_daily(os.path.join(store_dir, metric + ".csv"))
        rows = weekly(daily, last_day)
        if not rows:
            sys.exit("{}: no complete week to publish".format(metric))
        path = os.path.join(data_dir, "weekly-{}.csv".format(metric))
        with open(path, "w", newline="\n", encoding="utf-8") as fh:
            fh.write("_date,total_{0},unique_{0}\n".format(metric))
            for row in rows:
                fh.write("{},{},{}\n".format(*row))
        print("{}: {} weeks written, last week starts {}".format(metric, len(rows), rows[-1][0]))
    extra = set(os.listdir(data_dir)) - ALLOWED_DATA
    if extra:
        sys.exit("Unexpected files in site data: {}".format(sorted(extra)))
    for root, _, files in os.walk(out_dir):
        for name in sorted(files):
            print(os.path.relpath(os.path.join(root, name), out_dir).replace(os.sep, "/"))


if __name__ == "__main__":
    main()

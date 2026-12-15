#!/usr/bin/env python3
"""Build the public statistics site.

Usage: build_traffic_site.py <store_dir> <out_dir>

Copies .github/traffic-dashboard (minus tests/ and docs/) to <out_dir> and
adds <store_dir>/views.csv and clones.csv as <out_dir>/data/. Fails unless
each CSV has exactly the columns _date,total_<m>,unique_<m> with a date and
two whole numbers per row, so nothing but daily counts can be published.
"""
import csv
import datetime as dt
import os
import shutil
import sys

SITE_SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "traffic-dashboard")
METRICS = ("views", "clones")


def check(path, metric):
    with open(path, newline="", encoding="utf-8") as fh:
        reader = csv.reader(fh)
        header = next(reader)
        if header != ["_date", "total_" + metric, "unique_" + metric]:
            sys.exit("{}: unexpected columns {}".format(path, header))
        n = 0
        for rec in reader:
            if not rec:
                continue
            dt.date.fromisoformat(rec[0])
            if len(rec) != 3 or not rec[1].isdigit() or not rec[2].isdigit():
                sys.exit("{}: malformed row {}".format(path, n + 2))
            n += 1
    return n


def main():
    store_dir, out_dir = sys.argv[1], sys.argv[2]
    if os.path.exists(out_dir):
        shutil.rmtree(out_dir)
    shutil.copytree(SITE_SRC, out_dir, ignore=shutil.ignore_patterns("tests", "docs", "README.md"))
    for metric in METRICS:
        src = os.path.join(store_dir, metric + ".csv")
        rows = check(src, metric)
        shutil.copyfile(src, os.path.join(out_dir, "data", metric + ".csv"))
        print("{}: {} daily rows published".format(metric, rows))
    for root, _, files in os.walk(out_dir):
        for name in sorted(files):
            print(os.path.relpath(os.path.join(root, name), out_dir).replace(os.sep, "/"))


if __name__ == "__main__":
    main()

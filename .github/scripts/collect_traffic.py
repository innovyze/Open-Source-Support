#!/usr/bin/env python3
"""Fetch GitHub repository traffic (views and clones) and write CSV files.

Replacement for the innovyze/repository-traffic-action fork (v0.1.8). Python
standard library only, so there is nothing to patch or audit.

Output (same as the fork): <out_dir>/views.csv and <out_dir>/clones.csv, each
  _date,total_<metric>,unique_<metric>
  YYYY-MM-DD,<count>,<uniques>
one row per day returned by the traffic API (about the last 14 days), oldest
first, LF line endings. Merging into data/*.csv stays in the workflow.

Environment:
  TRAFFIC_ACTION_TOKEN  token with push access to the repository (required)
  REPOSITORY_NAME       owner/name (falls back to GITHUB_REPOSITORY)
  TRAFFIC_OUT_DIR       output directory (default: traffic)
"""
import json
import os
import sys
import urllib.error
import urllib.request

API = "https://api.github.com"


def fetch(repo, metric, token):
    req = urllib.request.Request(
        "{}/repos/{}/traffic/{}".format(API, repo, metric),
        headers={
            "Authorization": "Bearer " + token,
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "traffic-collector",
        },
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)[metric]


def to_csv(rows, metric):
    lines = ["_date,total_{0},unique_{0}".format(metric)]
    for row in sorted(rows, key=lambda r: r["timestamp"]):
        # timestamps are midnight UTC, e.g. 2026-12-01T00:00:00Z
        lines.append("{},{},{}".format(
            row["timestamp"][:10], row["count"], row["uniques"]))
    return "\n".join(lines) + "\n"


def main():
    token = os.environ.get("TRAFFIC_ACTION_TOKEN")
    if not token:
        sys.exit("TRAFFIC_ACTION_TOKEN is not set")
    repo = os.environ.get("REPOSITORY_NAME") or os.environ["GITHUB_REPOSITORY"]
    out_dir = os.environ.get("TRAFFIC_OUT_DIR", "traffic")
    os.makedirs(out_dir, exist_ok=True)
    for metric in ("views", "clones"):
        try:
            rows = fetch(repo, metric, token)
        except urllib.error.HTTPError as err:
            sys.exit("GitHub API error {} for {}".format(err.code, metric))
        path = os.path.join(out_dir, metric + ".csv")
        with open(path, "w", newline="\n", encoding="utf-8") as fh:
            fh.write(to_csv(rows, metric))
        print("Wrote {} rows to {}".format(len(rows), path))


if __name__ == "__main__":
    main()

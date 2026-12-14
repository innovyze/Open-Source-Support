# Traffic statistics page

Source of the public page at https://innovyze.github.io/Open-Source-Support/ (Daily Traffic, Insights, Milestones; D3, no build step).

How it is published: `.github/workflows/traffic.yml` runs daily. It fetches the last 14 days of traffic (GitHub keeps no more), merges them into `data/views.csv` and `data/clones.csv` on the `traffic-analysis` branch, then `.github/scripts/build_traffic_site.py` copies this folder (without `tests/`, `docs/` and this README) plus those two CSVs into the site and deploys it to GitHub Pages. The CSVs hold dates and counts only.

If a run fails, an issue labelled `traffic-alert` opens. One successful run inside any 14-day window keeps the history complete.

Edit milestones in `data/milestones.json`. Reconstructed periods are listed in `assets/js/config.js`.

Preview locally, from the repo root, with a folder holding `views.csv` and `clones.csv`:

```
python3 .github/scripts/build_traffic_site.py <folder> _site
python3 -m http.server 8000 --directory _site
```

Brand checks: `node --test .github/traffic-dashboard/tests/brand-contract.test.mjs`.

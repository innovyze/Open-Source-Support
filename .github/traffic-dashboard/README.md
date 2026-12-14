# Traffic statistics page

Source of the public page at https://innovyze.github.io/Open-Source-Support/ (Weekly traffic, Insights, Milestones; D3, no build step).

How it is published: `.github/workflows/traffic.yml` runs daily. It fetches the last 14 days of traffic, merges them into the private daily history, then `.github/scripts/build_traffic_site.py` copies this folder (without `tests/` and `docs/`) and writes `data/weekly-views.csv` and `data/weekly-clones.csv`: complete Monday-to-Sunday weeks only. The daily history is never published.

Edit milestones in `data/milestones.json`. Reconstructed periods are listed in `assets/js/config.js`.

Preview locally with a daily CSV pair (`_date,total_views,unique_views` / `_date,total_clones,unique_clones`) in some folder:

```
python3 .github/scripts/build_traffic_site.py <folder-with-views.csv-and-clones.csv> _site
python3 -m http.server 8000 --directory _site
```

Brand checks: `node --test .github/traffic-dashboard/tests/brand-contract.test.mjs`.

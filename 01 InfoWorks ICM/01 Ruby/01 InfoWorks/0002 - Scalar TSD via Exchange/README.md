# Scalar TSD via Exchange (ICM Exchange)

Example that creates a scalar time series database (TSD) with an observed stream, then loads data into it from a CSV file with `WSOpenTSD#time_series_data_add`.

The example uses rainfall data: the sample file is 15-minute rainfall intensity in mm/hr, and the stream is set up as Rainfall intensity. For other data, change the stream units (see [Configuration](#configuration)) and supply your own CSV file.

**IMPORTANT:** Run this script from **ICMExchange**, not the InfoWorks ICM UI.

## Version status

| ICM version | Status |
|-------------|--------|
| 2026.3 Exchange | Validated. |
| 2027.x Exchange | **`WSOpenTSD` is not currently working.** `WSTSDObject#open` succeeds, but every `WSOpenTSD` instance method fails with `TypeError: wrong argument type WSOpenTSD (expected Class)`. |

This example will not currently function on 2027.x. This README will be updated when a fix is available. Until then, load the TSD with 2026.3 Exchange. A run that uses the TSD can still be simulated with 2027.x.

## Files

| File | Purpose |
|------|---------|
| [tsd_load_observed_data_add.rb](tsd_load_observed_data_add.rb) | Create or reuse a scalar TSD and observed stream, then load the CSV points with `time_series_data_add`. |
| [sample/rainfall_15min.csv](sample/rainfall_15min.csv) | Synthetic 15-minute rainfall intensity (mm/hr), 12 values. |

## Configuration

Edit the constants at the top of the script. They contain placeholder paths and names that you must change.

| Constant | Purpose |
|----------|---------|
| `DATABASE` | Standalone database path, for example `C:/Data/Example.icmm` |
| `TSD_GROUP_PATH` | Model group that holds the TSD, for example `>MASG~Example>MODG~TSDs` |
| `TSD_NAME` | Scalar TSD object name (created if it does not exist) |
| `STREAM_NAME` | Observed stream name (created if it does not exist) |
| `STREAM_UNITS_TYPE` | Stream `units` code, shown as **Units type** in the UI. `R` is Rainfall intensity |
| `STREAM_EXTERNAL_UNITS` | Stream `exUnits`, shown as **External units** in the UI, for example `mm/hr` |
| `STREAM_INTERVAL_SECONDS` | Stream data interval in seconds |
| `CSV_FILE` | CSV file to load. Defaults to `sample/rainfall_15min.csv` next to the script |

The script is safe to re-run: an existing TSD or stream with the same name is reused, and each run adds the file's points as a new TSD version.

The batch file assumes a default install path. Edit `ExchangePath` to match your ICM year and edition.

## Sample data format

CSV with no header row, one timestamp and value per line. Timestamps are read as UTC.

```text
dd/mm/yyyy hh:nn,value
```

Example: `12/10/2015 14:15,0.3` is 0.3 mm/hr at 14:15 on 12 October 2015. Lines that do not match the format are skipped.

## Usage

Edit the constants, then run the script with ICMExchange

Expected output:

```text
TSD data_add script completed successfully.
TSD=scalar_custom_exchange, stream=Custom_In: recordCount=12, latestData=...
Parsed 12 points from ...rainfall_15min.csv
Sample from time_series_data_get (limit 3): [...]
```

## Using the data in a run

A run reads the TSD as at its **TSD version time** (run dialog, **TSD Options**). The run only sees data added before that time.

- The version time is set when the run is first simulated. Later simulations of the same run, and copies of it, keep that time, so they do not see data added afterwards.
- To use newly loaded data, either create a new run that uses the TSD, or copy an existing run and click **Use latest** on its TSD version time. Both are done in the UI.
- Exchange cannot currently set the run's TSD or its version time, so this step cannot be scripted. This README will be updated if that changes.

Once the run is set up, its simulations can be launched from the UI or from Exchange (see [0007 - Running simulations](../0007%20-%20Running%20simulations/)).

## Notes on the WSOpenTSD API

These behaviours were observed on 2026.3 Exchange and add detail to the Help topic.

- **Load and save.** Call `streams_load(0)` before reading or changing streams, and `streams_save(comment)` to persist changes.
- **`stream_new(streamType, streamName)`** takes two arguments, for example `stream_new(0, 'Custom_In')` for an observed stream.
- **Stream units.** Set both `units` (UI **Units type**, a code such as `R` for Rainfall intensity) and `exUnits` (UI **External units**, such as `mm/hr`). If either is blank, the TSD can be viewed in the UI but a simulation that uses it fails. For other quantities, read the `units` code from a stream configured in the UI with `stream_by_name`.
- **Timestamps.** Use Ruby `Time` (for example `Time.utc(...)`) for the `t` key in `time_series_data_add` data. `DateTime` raises `NoMethodError: undefined method 'to_f'`.
- **No external data source needed.** `time_series_data_add` writes directly to the stream. It does not read, move or archive the source file.
- **No `close`.** `WSTSDObject` has no `close` method. End the script instead.

## Limitations

- Scalar TSD, observed streams only. Spatial TSD and forecast streams (`forecast_data_add`) are not covered.
- Loading from an external data source (UI **Update data**, or **Refresh time series** on a run) is not covered.
- Each run of the script adds all points in the file. It does not check for points already in the stream.

## References

- [WSOpenTSD (ICM Exchange Help)](https://help.autodesk.com/view/IWICMS/2027/ENU/?guid=Innovyze_Exchange_Classes_ICM_wsopentsd_html)
- Updating Time Series Data (ICM Help)

# Scalar TSD via Exchange (ICM Exchange)

Examples that load observed data into a scalar time series database (TSD) with `WSOpenTSD#time_series_data_add`, then create a run that uses the TSD.

The examples use rainfall data: the sample file is 15-minute rainfall intensity in mm/hr, and the stream is set up as Rainfall intensity. For other data, change the stream units (see [Configuration](#configuration)) and supply your own CSV file.

**IMPORTANT:** Run these scripts from **ICMExchange**, not the InfoWorks ICM UI.

## Version status

| Script | 2026.3 Exchange | 2027.x Exchange |
|--------|-----------------|-----------------|
| [EX_script.rb](EX_script.rb) (load data) | Validated | **Not currently working** (see below) |
| [EX_script_new_run.rb](EX_script_new_run.rb) (create run) | Not tested | Validated on 2027.2 |

On 2027.x Exchange, `WSTSDObject#open` succeeds but every `WSOpenTSD` instance method fails with `TypeError: wrong argument type WSOpenTSD (expected Class)`, so `EX_script.rb` will not currently function. This README will be updated when a fix is available. Until then, load the TSD with 2026.3 Exchange. `EX_script_new_run.rb` does not use `WSOpenTSD`.

## Files

| File | Purpose |
|------|---------|
| [EX_script.rb](EX_script.rb) | Create or reuse a scalar TSD and observed stream, then load the CSV points with `time_series_data_add`. |
| [EX_script_new_run.rb](EX_script_new_run.rb) | Create a new run that uses the TSD, and optionally simulate it on the local agent. |
| [sample/rainfall_15min.csv](sample/rainfall_15min.csv) | Synthetic 15-minute rainfall intensity (mm/hr), 12 values. |

## Workflow

1. Run `EX_script.rb` with 2026.3 Exchange to load the data.
2. Run `EX_script_new_run.rb` to create a run that uses the TSD. Set `LAUNCH_SIM = true` to simulate it, or simulate it from the UI or another script (see [0007 - Running simulations](../0007%20-%20Running%20simulations/)).

Each time new data is loaded, create a new run to use it (see [Runs and TSD versions](#runs-and-tsd-versions)).

## Prerequisites

- ICM Exchange 2026.3 for `EX_script.rb` (see [Version status](#version-status)).
- A standalone database containing a model group to hold the TSD and run, and a network whose time-varying data reads the TSD stream.
- For `LAUNCH_SIM = true`: the InfoWorks Agent available on the local machine.

## Configuration

Edit the constants at the top of each script. They contain placeholder paths and names that you must change.

### EX_script.rb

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

### EX_script_new_run.rb

| Constant | Purpose |
|----------|---------|
| `DATABASE` | Standalone database path |
| `RUN_GROUP_PATH` | Model group to hold the run |
| `RUN_NAME` | Run name. Must be unique in the model group |
| `NETWORK_PATH` | Scripting path of the network used by the run |
| `COMMIT_ID` | Network commit. `nil` uses the latest |
| `TSD_PATH` | Scripting path of the scalar TSD, for example `>MASG~Example>MODG~TSDs>TSDB~scalar_custom_exchange` |
| `START_TIME` / `END_TIME` | Absolute simulation start and end, as Ruby `DateTime` |
| `LAUNCH_SIM` | `true` simulates the run on the local agent after creating it |

## Sample data format

CSV with no header row, one timestamp and value per line. Timestamps are read as UTC.

```text
dd/mm/yyyy hh:nn,value
```

Example: `12/10/2015 14:15,0.3` is 0.3 mm/hr at 14:15 on 12 October 2015. Lines that do not match the format are skipped.

## Usage

Edit the constants, then run each script with ICMExchange.

Expected output for `EX_script.rb`:

```text
TSD data_add script completed successfully.
TSD=scalar_custom_exchange, stream=Custom_In: recordCount=12, latestData=2015-10-12 16:45:00 UTC
Parsed 12 points from ...rainfall_15min.csv
Sample from time_series_data_get (limit 3): [...]
```

Expected output for `EX_script_new_run.rb` with `LAUNCH_SIM = true`:

```text
Created run: >MASG~Example>MODG~TSDs>RUN~TSD run
Simulations: Live data
Sim Live data status=Success
Check the simulation log for the TSD name and version used.
```

The simulation log names the TSD and version, for example:

```text
Run TSD run uses data from scalar time series data objects (TSD objects)
(latest version)
Scalar time series data 'scalar_custom_exchange', version 2
```

## Runs and TSD versions

A run reads the TSD as at its **TSD version time** (run dialog, **TSD Options**). The run only sees data added before that time.

- The version time is set when the run is first simulated. Later simulations of the same run, and copies of it, keep that time, so they do not see data added afterwards.
- A new run created after the data is loaded uses the latest version, which is what `EX_script_new_run.rb` does.
- In the UI, **Use latest** on a run's TSD Options moves the version time forward. Exchange cannot currently set the version time on an existing run, and fields cannot be set on existing run objects.

## Notes on new_run with a TSD

These behaviours were observed on 2027.2 Exchange.

- **Fourth argument.** Pass the TSD id (`tsd.id`) as the fourth `new_run` argument (`rainfalls_and_flow_surveys_tsd`). Passing the TSD `WSModelObject` raised `unable to set events parameter - object ... is of type Scalar time series data, expected Rainfall event or Flow survey`, although the Help lists a TSD object as accepted.
- **`UseLiveData`.** Set `'UseLiveData' => true` in the options hash (**Use TSD** in the UI). It makes `new_run` read the ids in the fourth argument as TSD ids rather than rainfall events.
- **Start and end.** The example sets absolute `'Start Time'` and `'End Time'` (Ruby `DateTime`) with `'End Duration' => true`.
- **Not in the options hash.** `'TSDB'` cannot be set in the options hash (`TSDB: Can't set this field`). Pass the TSD as the fourth argument instead.
- **Readback.** `run['TSDB']` reads `nil` even for a run that uses a TSD. Check the run in the UI or the simulation log.
- The Help also documents arrays of TSD ids, negative ids for spatial TSDs, and `'RefreshTSDB' => true` to refresh from external sources before pre-processing. These are not covered by this example.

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
- Each run of `EX_script.rb` adds all points in the file. It does not check for points already in the stream.
- `EX_script_new_run.rb` sets only the run options shown. Other run options take their defaults.

## References

- [WSOpenTSD (ICM Exchange Help)](https://help.autodesk.com/view/IWICMS/2027/ENU/?guid=Innovyze_Exchange_Classes_ICM_wsopentsd_html)
- [WSModelObject, including new_run (ICM Exchange Help)](https://help.autodesk.com/view/IWICMS/2027/ENU/?guid=Innovyze_Exchange_Classes_ICM_wsmodelobject_html)
- Updating Time Series Data (ICM Help)

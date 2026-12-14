# Scalar TSD via Exchange: create an observed stream with no external data source and
# load it from a CSV file using time_series_data_add. The sample data is 15-minute rainfall
# intensity in mm/hr; change the stream units to match other data.
#
# Run from ICMExchange only (not the InfoWorks ICM UI).
# Validated on ICM 2026.3 Exchange. Does not currently work on ICM 2027.x Exchange
# (see README.md).
#
# Edit the constants below before running.

# --- Configuration ----------------------------------------------------------

DATABASE = 'C:/Data/Example.icmm'                  # Standalone database path
TSD_GROUP_PATH = '>MASG~Example>MODG~TSDs'         # Model group that holds the TSD
TSD_NAME = 'scalar_custom_exchange'                # Scalar TSD object name
STREAM_NAME = 'Custom_In'                          # Observed stream name
STREAM_UNITS_TYPE = 'R'                            # Units type code; 'R' = Rainfall intensity (UI Units type column)
STREAM_EXTERNAL_UNITS = 'mm/hr'                    # Units of the values in the source (UI External units column)
STREAM_INTERVAL_SECONDS = 900.0

# CSV file with lines of the form dd/mm/yyyy hh:nn,value
# Defaults to the sample file next to this script.
SCRIPT_DIR = __dir__ || Dir.pwd
CSV_FILE = File.join(SCRIPT_DIR, 'sample', 'rainfall_15min.csv')

# --- Helpers ----------------------------------------------------------------

# Parses lines of the form dd/mm/yyyy hh:nn,value into Data Value hashes.
# The 't' key must be a Ruby Time. DateTime raises NoMethodError in time_series_data_add on 2026.3.
def parse_csv_file(path)
  rows = []
  File.readlines(path).each do |line|
    line = line.strip
    next if line.empty?

    match = %r{\A(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}),(.+)\z}.match(line)
    next if match.nil?

    t = Time.utc(match[3].to_i, match[2].to_i, match[1].to_i, match[4].to_i, match[5].to_i, 0)
    rows << { 't' => t, 'value' => match[6].to_f }
  end
  rows
end

# --- Open or create the scalar TSD and stream -------------------------------

db = WSApplication.open(DATABASE)
tsd_group = db.model_object(TSD_GROUP_PATH)
raise "Model group not found: #{TSD_GROUP_PATH}" if tsd_group.nil?

scalar = db.model_object("#{tsd_group.path}>TSDB~#{TSD_NAME}") rescue nil
scalar = tsd_group.new_model_object('TSDB', TSD_NAME) if scalar.nil?
open_tsd = scalar.open
open_tsd.streams_load(0)

st = open_tsd.stream_by_name(STREAM_NAME)
if st.nil?
  strm = open_tsd.stream_new(0, STREAM_NAME) # (streamType, streamName); 0 = observed
  open_tsd.stream_update(strm.merge(
    'streamName' => STREAM_NAME,
    'streamType' => 0,
    'units' => STREAM_UNITS_TYPE,
    'exUnits' => STREAM_EXTERNAL_UNITS,
    'dataInterval' => STREAM_INTERVAL_SECONDS
  ))
  open_tsd.streams_save('Add observed stream')
  open_tsd.streams_load(0)
  st = open_tsd.stream_by_name(STREAM_NAME)
end

stream_id = st['streamId']
raise 'No streamId after save' if stream_id.nil? || stream_id.zero?

# --- Load data --------------------------------------------------------------

points = parse_csv_file(CSV_FILE)
raise "No points parsed from #{CSV_FILE}" if points.empty?

open_tsd.time_series_data_add(stream_id, points, "Load from #{File.basename(CSV_FILE)} via Exchange")
open_tsd.streams_save('Persist time series')

open_tsd.streams_load(0)
st_after = open_tsd.stream_by_name(STREAM_NAME)
sample = open_tsd.time_series_data_get(stream_id, 'min', 'max', { 'limit' => 3 })

puts 'TSD data_add script completed successfully.'
latest_data = st_after['latestData']
latest_data = latest_data.getutc if latest_data.respond_to?(:getutc) # Time otherwise prints in local time
puts "TSD=#{TSD_NAME}, stream=#{STREAM_NAME}: recordCount=#{st_after['recordCount']}, latestData=#{latest_data}"
puts "Parsed #{points.length} points from #{CSV_FILE}"
puts "Sample from time_series_data_get (limit 3): #{sample.inspect}"

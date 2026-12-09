# ============================================================================
# InfoAsset Manager UI / Exchange Script
# Script: UIIE-NodeTraceUpstream_CatchmentBelowDistance.rb
# Purpose: For each seed manhole, sum upstream pipe lengths (upstream catchment).
#          Export and select only manholes whose upstream catchment does not reach
#          the prompted distance (total upstream length < threshold, e.g. 100 m).
# Based on: UI-PipesTraceUpstream_SumPipeLengths.rb (upstream length summation)
# Run from: Network > Run Ruby Script (Collection Network open), or IExchange
# Writes:   Optional CSV; optional new Selection List (see prompt / Exchange header)
# UI end:   GeoPlan selection = manholes not within the distance (always when any match)
#           CSV when Output folder is set; Selection List when Asset Group ID is set
# CSV:      new file writes headers; existing file with matching headers is appended (never overwritten)
# Log:      Script Output lists every node_id and catchment (m); completion dialog is summary only
# ============================================================================

require 'csv'
require 'fileutils'

# --- User configuration ---
NODE_TABLE = 'cams_manhole'.freeze

# Pipe status values to skip during upstream trace (typical: abandoned). Empty = trace all links.
PIPE_STATUS_EXCLUDE = 'AB'.freeze

CSV_COLUMNS = [
  'Node_ID',
  'Node_Type',
  'Upstream_Catchment_Length_m',
  'Not_Within_Specified_Distance',
  'Specified_Distance_m',
].freeze
# --- End user configuration ---

# --- Exchange configuration (ignored when run from the UI) ---
exchange_database = '//localhost:40000/IA'
collection_network_id = 1
use_current_selection = false
selection_list_ids = ''
specified_upstream_distance_m = 100.0
asset_group_id = ''
selection_list_name = ''
output_folder = ''
output_filename = ''
# --- End Exchange configuration ---

PROGRESS_EVERY = 500
DIALOG_MAX_LINES = 20
SCRIPT_REVISION = '2026-03-26-wslink-length'.freeze

$script_log = []
$summary_log = []

def report(message)
  text = message.to_s
  puts text
  $script_log << text
end

def report_summary(message)
  report(message)
  $summary_log << message.to_s
end

def dialog_text_from_log(log_lines, max_lines = DIALOG_MAX_LINES)
  lines = log_lines.is_a?(Array) ? log_lines.dup : log_lines.to_s.split("\n")
  return lines.join("\n") if lines.length <= max_lines

  keep = max_lines - 1
  keep = 1 if keep < 1
  visible = lines[0, keep]
  visible << "... (#{lines.length - keep} more line(s) - see Ruby Script Output for full log)"
  visible.join("\n")
end

def prompt_val(prompt_result, index, default = nil)
  return default if prompt_result.nil?
  return prompt_result[index] if prompt_result.is_a?(Array)

  default
end

def prompt_bool(value)
  value == true || value.to_s.strip.downcase == 'true'
end

def win_join(*parts)
  parts.map { |p| p.to_s.strip.gsub('/', '\\').chomp('\\') }
       .reject(&:empty?)
       .join('\\')
end

def default_run_basename
  "Upstream_Catchment_#{Time.now.strftime('%Y%m%d_%H%M%S')}"
end

def default_output_filename
  "#{default_run_basename}.csv"
end

def parse_selection_list_ids(text)
  text.to_s.split(/[,;\s]+/).map(&:strip).reject(&:empty?).map do |part|
    Integer(part, 10)
  end
rescue ArgumentError
  []
end

def parse_positive_number(value, field_name)
  text = value.to_s.strip
  raise "ERROR: #{field_name} is required." if text.empty?

  number = Float(text)
  raise "ERROR: #{field_name} must be greater than zero." unless number > 0

  number
rescue ArgumentError
  raise "ERROR: #{field_name} must be a number."
end

def parse_positive_integer(value, field_name = 'Value')
  text = value.to_s.strip
  return nil if text.empty?

  number = Integer(text, 10)
  raise "ERROR: #{field_name} must be greater than zero." unless number > 0

  number
rescue ArgumentError
  raise "ERROR: #{field_name} must be a positive integer."
end

def resolve_asset_group(db, group_id)
  group = db.model_object_from_type_and_id('Asset Group', group_id)
  return group unless group.nil?

  db.model_object_from_type_and_id('Asset group', group_id)
end

def create_selection_list(asset_group, base_name)
  name = base_name
  suffix = 2

  begin
    selection_list = asset_group.new_model_object('Selection List', name)
  rescue RuntimeError => e
    raise unless e.message.to_s.downcase.include?('name already in use')

    name = "#{base_name} (#{suffix})"
    suffix += 1
    retry
  end

  [selection_list, name]
end

def selection_list_name_from_settings(settings)
  name = settings[:selection_list_name].to_s.strip
  return name unless name.empty?

  csv_name = settings[:output_filename].to_s.strip
  csv_name = default_output_filename if csv_name.empty?
  csv_name.sub(/\.csv\z/i, '')
end

def asset_group_id_for_selection_list?(settings)
  settings[:asset_group_id].to_s.strip != ''
end

def csv_export_requested?(settings)
  settings[:output_folder].to_s.strip != ''
end

def save_selection_list_from_current_selection(net, db, settings, node_count)
  group_id = parse_positive_integer(settings[:asset_group_id], 'Asset Group ID')
  raise 'ERROR: Asset Group ID must be a positive integer when saving a Selection List.' if group_id.nil?

  asset_group = resolve_asset_group(db, group_id)
  raise "ERROR: Asset Group ID #{group_id} was not found." if asset_group.nil?

  base_name = selection_list_name_from_settings(settings)
  selection_list, final_name = create_selection_list(asset_group, base_name)
  net.save_selection(selection_list)

  {
    id: selection_list.id,
    name: final_name,
    count: node_count,
  }
end

def link_field_value(link, field_name)
  return nil if link.nil?

  begin
    return link[field_name] if link.respond_to?(:[])
  rescue StandardError
    nil
  end

  begin
    return link.send(field_name) if link.respond_to?(field_name)
  rescue StandardError
    nil
  end

  nil
end

def link_row_object(net, link)
  return nil if net.nil? || link.nil?

  table = begin
    link.table
  rescue StandardError
    nil
  end
  id = begin
    link.id
  rescue StandardError
    nil
  end
  return nil if table.to_s.strip.empty? || id.to_s.strip.empty?

  net.row_object(table.to_s, id.to_s)
rescue StandardError
  nil
end

def link_length_metres(link, net)
  length = link_field_value(link, 'length')
  return length.to_f unless length.nil?

  ro = link_row_object(net, link)
  unless ro.nil?
    length = link_field_value(ro, 'length')
    return length.to_f unless length.nil?
  end

  0.0
end

def pipe_traversable?(link)
  return false if link.nil?
  return true if PIPE_STATUS_EXCLUDE.to_s.strip.empty?

  status = link_field_value(link, 'status')
  status.to_s.strip.upcase != PIPE_STATUS_EXCLUDE.to_s.strip.upcase
end

def node_upstream_links(node)
  return [] if node.nil?

  links = node.us_links
  return [] if links.nil?

  links
end

def link_upstream_node(link)
  return nil if link.nil?

  node = link.us_node
  return node unless node.nil?
  return link.navigate1('us_node') if link.respond_to?(:navigate1)

  nil
end

def sum_upstream_pipe_length(start_node, net)
  total = 0.0
  queue = []
  touched_links = []

  enqueue = lambda do |link|
    return if link.nil?
    return if link._seen
    return unless pipe_traversable?(link)

    link._seen = true
    touched_links << link
    queue << link
  end

  node_upstream_links(start_node).each { |link| enqueue.call(link) }

  while queue.size > 0
    link = queue.shift
    total += link_length_metres(link, net)

    us_node = link_upstream_node(link)
    node_upstream_links(us_node).each { |next_link| enqueue.call(next_link) }
  end

  total
ensure
  touched_links.each { |l| l._seen = false }
end

def database_for_network(net)
  if net.respond_to?(:database)
    begin
      db = net.database
      return db unless db.nil?
    rescue StandardError
      nil
    end
  end

  if WSApplication.respond_to?(:current_database)
    begin
      return WSApplication.current_database
    rescue StandardError
      nil
    end
  end

  nil
end

def resolve_selection_list(db, selection_list_id)
  return nil if db.nil?

  ['Selection List', 'Selection list'].each do |type_name|
    begin
      mo = db.model_object_from_type_and_id(type_name, selection_list_id)
      return mo unless mo.nil?
    rescue StandardError
      nil
    end
  end

  nil
end

def seed_nodes_from_selection(net)
  rows = []
  if net.respond_to?(:row_objects_selection)
    rows = net.row_objects_selection(NODE_TABLE)
  elsif net.respond_to?(:row_object_collection_selection)
    rows = net.row_object_collection_selection(NODE_TABLE)
  end
  rows = rows.to_a if rows.respond_to?(:to_a)
  rows
end

def seed_nodes_from_selection_lists(net, db, list_ids)
  nodes_by_object_id = {}

  list_ids.each do |list_id|
    mo = resolve_selection_list(db, list_id)
    if mo.nil?
      report_summary "WARNING: Selection List ID #{list_id} was not found - skipped."
      next
    end

    list_name = mo.respond_to?(:name) ? mo.name.to_s.strip : ''
    report_summary "Loading Selection List #{list_id}#{list_name.empty? ? '' : " (#{list_name})"}"

    net.clear_selection
    net.load_selection(list_id)

    seed_nodes_from_selection(net).each do |node|
      nodes_by_object_id[node.id] = node
    end
  end

  net.clear_selection
  nodes_by_object_id.values
end

def open_collection_network
  if WSApplication.ui?
    net = WSApplication.current_network
    raise 'ERROR: No network is open. Open a Collection Network on the GeoPlan first.' if net.nil?

    return [net, database_for_network(net)]
  end

  db = WSApplication.open(exchange_database)
  dbnet = db.model_object_from_type_and_id('Collection Network', collection_network_id)
  raise "ERROR: Collection Network ID #{collection_network_id} was not found." if dbnet.nil?

  current_commit_id = dbnet.current_commit_id
  latest_commit_id = dbnet.latest_commit_id
  if latest_commit_id > current_commit_id
    report "Updating network from commit #{current_commit_id} to #{latest_commit_id}"
    dbnet.update
  else
    report 'Network is up to date'
  end

  [dbnet.open, db]
end

def ui_run_settings
  default_basename = default_run_basename

  prompt = WSApplication.prompt(
    'Upstream catchment not within distance',
    [
      ['Specified upstream catchment distance (m):', 'String', '100'],
      ['Use current GeoPlan node selection?', 'Boolean', false],
      ['Selection List ID(s), comma-separated (when not using selection)', 'String', ''],
      ['Output folder (optional - CSV export when set):', 'String', '', nil, 'FOLDER', 'Select output folder'],
      ['Output filename:', 'String', "#{default_basename}.csv"],
      ['Asset Group ID (optional - saves Selection List when set)', 'String', ''],
      ['Selection List name:', 'String', default_basename],
    ],
    false
  )

  if prompt.nil?
    WSApplication.message_box('Dialog closed - script cancelled.', 'OK', '!', false) if WSApplication.respond_to?(:message_box)
    raise 'abort'
  end

  {
    threshold_m: parse_positive_number(prompt_val(prompt, 0, '100'), 'Specified upstream catchment distance (m)'),
    use_current_selection: prompt_bool(prompt_val(prompt, 1, false)),
    selection_list_ids: parse_selection_list_ids(prompt_val(prompt, 2, '')),
    output_folder: prompt_val(prompt, 3, '').to_s.strip,
    output_filename: prompt_val(prompt, 4, "#{default_basename}.csv").to_s.strip,
    asset_group_id: prompt_val(prompt, 5, '').to_s.strip,
    selection_list_name: prompt_val(prompt, 6, default_basename).to_s.strip,
  }
end

def exchange_run_settings
  folder = output_folder.to_s.strip
  filename = output_filename.to_s.strip
  basename = default_run_basename

  if csv_export_requested?({ output_folder: folder })
    filename = default_output_filename if filename.empty?
    basename = filename.sub(/\.csv\z/i, '')
  else
    filename = ''
  end

  list_name = selection_list_name.to_s.strip
  list_name = basename if list_name.empty?

  {
    threshold_m: parse_positive_number(specified_upstream_distance_m, 'specified_upstream_distance_m'),
    use_current_selection: use_current_selection,
    selection_list_ids: parse_selection_list_ids(selection_list_ids),
    output_folder: folder,
    output_filename: filename,
    asset_group_id: asset_group_id.to_s.strip,
    selection_list_name: list_name,
  }
end

def resolve_csv_output_path(settings)
  return nil unless csv_export_requested?(settings)

  name = settings[:output_filename].to_s.strip
  name = default_output_filename if name.empty?
  name += '.csv' unless name.downcase.end_with?('.csv')

  win_join(settings[:output_folder].to_s.strip, name)
end

def collect_seed_nodes(net, db, settings)
  if settings[:use_current_selection]
    nodes = seed_nodes_from_selection(net)
    report_summary "Seed source: current GeoPlan selection (#{nodes.length} node(s))"
    return nodes
  end

  if settings[:selection_list_ids].empty?
    raise 'ERROR: Turn on current selection or enter one or more Selection List ID(s).'
  end

  nodes = seed_nodes_from_selection_lists(net, db, settings[:selection_list_ids])
  report_summary "Seed source: Selection List ID(s) #{settings[:selection_list_ids].join(', ')} (#{nodes.length} unique node(s))"
  nodes
end

def catchment_not_within_distance?(length_m, threshold_m)
  length_m < threshold_m
end

def build_export_rows(seed_nodes, threshold_m, net)
  rows = []
  not_within_distance_nodes = []
  selected_entries = []
  outside_length_entries = []
  not_within_count = 0
  processed = 0
  threshold_rounded = threshold_m.round(6)

  seed_nodes.each do |seed|
    length_m = sum_upstream_pipe_length(seed, net).round(3)
    not_within = catchment_not_within_distance?(length_m, threshold_m)
    node_id = seed['node_id'].to_s
    entry = { node_id: node_id, length_m: length_m }

    if not_within
      not_within_count += 1
      not_within_distance_nodes << seed
      selected_entries << entry
      rows << {
        'Node_ID' => node_id,
        'Node_Type' => seed['node_type'].to_s,
        'Upstream_Catchment_Length_m' => length_m,
        'Not_Within_Specified_Distance' => 'Y',
        'Specified_Distance_m' => threshold_rounded,
      }
    else
      outside_length_entries << entry
    end

    processed += 1
    if (processed % PROGRESS_EVERY).zero?
      report "Processed #{processed} / #{seed_nodes.length} node(s)..."
    end
  end

  [rows, not_within_count, processed, not_within_distance_nodes, selected_entries, outside_length_entries]
end

def report_node_length_details(selected_entries, outside_length_entries, threshold_m)
  selected_entries = [] if selected_entries.nil?
  outside_length_entries = [] if outside_length_entries.nil?

  report ''
  report '-' * 72
  report "Outside specified length (upstream catchment >= #{threshold_m} m) - not selected: #{outside_length_entries.length}"
  if outside_length_entries.empty?
    report '  (none)'
  else
    outside_length_entries.sort_by { |entry| entry[:node_id] }.each do |entry|
      report "  #{entry[:node_id]}\t#{entry[:length_m]} m"
    end
  end

  report ''
  report "Remaining selected (upstream catchment < #{threshold_m} m): #{selected_entries.length}"
  if selected_entries.empty?
    report '  (none)'
  else
    selected_entries.sort_by { |entry| entry[:node_id] }.each do |entry|
      report "  #{entry[:node_id]}\t#{entry[:length_m]} m"
    end
  end
  report '-' * 72
end

def apply_output_selection(net, nodes, threshold_m)
  net.clear_selection
  nodes.each { |node| node.selected = true }
  report_summary "GeoPlan selection set to #{nodes.length} manhole(s) with upstream catchment < #{threshold_m} m."
end

def read_csv_header_row(output_path)
  return nil unless File.exist?(output_path)
  return nil if File.zero?(output_path)

  CSV.open(output_path, 'r') { |csv| csv.shift }
end

def csv_headers_match?(header_row)
  return false if header_row.nil?

  header_row.map(&:to_s) == CSV_COLUMNS
end

def write_csv(output_path, rows)
  dir = File.dirname(output_path)
  FileUtils.mkdir_p(dir) unless dir.empty? || dir == '.'

  existing_header = read_csv_header_row(output_path)

  if existing_header
    unless csv_headers_match?(existing_header)
      raise "ERROR: CSV already exists with different headers - append aborted (file not changed).\n#{output_path}"
    end

    CSV.open(output_path, 'a') do |csv|
      rows.each do |row|
        csv << CSV_COLUMNS.map { |column| row[column].to_s }
      end
    end
    :appended
  else
    CSV.open(output_path, 'w', write_headers: true, headers: CSV_COLUMNS) do |csv|
      rows.each do |row|
        csv << CSV_COLUMNS.map { |column| row[column].to_s }
      end
    end
    :created
  end
end

# ---------------------------------------------------------------------------
$script_log = []
$summary_log = []
start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)

net, db = open_collection_network
settings = WSApplication.ui? ? ui_run_settings : exchange_run_settings

report_summary "Script revision: #{SCRIPT_REVISION}"
output_csv = resolve_csv_output_path(settings)
report_summary "Specified upstream catchment distance: #{settings[:threshold_m]} m"
report_summary "CSV export: #{output_csv.nil? ? 'No' : output_csv}"
report_summary "Selection List: #{asset_group_id_for_selection_list?(settings) ? 'Yes (Asset Group ' + settings[:asset_group_id].to_s + ')' : 'No'}"

seed_nodes = collect_seed_nodes(net, db, settings)
raise 'ERROR: No seed manholes were found.' if seed_nodes.empty?

export_rows, not_within_count, processed, not_within_nodes, selected_entries, outside_length_entries = build_export_rows(
  seed_nodes,
  settings[:threshold_m],
  net
)

report_node_length_details(selected_entries, outside_length_entries, settings[:threshold_m])

report_summary ''
report_summary "Outside specified length (>= #{settings[:threshold_m]} m): #{outside_length_entries.length}"
report_summary "Remaining selected (< #{settings[:threshold_m]} m): #{selected_entries.length}"
report_summary 'Per-node listing: see Ruby Script Output'

if output_csv
  csv_action = write_csv(output_csv, export_rows)
  if csv_action == :appended
    report_summary "CSV appended: #{export_rows.length} row(s) -> #{output_csv}"
  else
    report_summary "CSV created: #{export_rows.length} row(s) -> #{output_csv}"
  end
end

saved_selection_list = nil
if not_within_nodes.length > 0
  apply_output_selection(net, not_within_nodes, settings[:threshold_m])

  if asset_group_id_for_selection_list?(settings)
    saved_selection_list = save_selection_list_from_current_selection(
      net,
      db,
      settings,
      not_within_nodes.length
    )
    report_summary "Selection List created: '#{saved_selection_list[:name]}' (ID #{saved_selection_list[:id]}, #{saved_selection_list[:count]} manhole(s))"
  end
elsif asset_group_id_for_selection_list?(settings)
  report_summary 'WARNING: No nodes not within the specified distance - Selection List not created.'
end

elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start_time
report_summary ''
report_summary '--- Run complete ---'
report_summary "Seed nodes processed: #{processed}"
report_summary "Not within specified distance (< #{settings[:threshold_m]} m): #{not_within_count}"
report_summary "GeoPlan selection: #{not_within_nodes.length} manhole(s)"
report_summary "Elapsed: #{elapsed.round(1)} s"
report_summary "CSV output: #{output_csv}" if output_csv

if WSApplication.ui? && WSApplication.respond_to?(:message_box)
  begin
    WSApplication.message_box(
      dialog_text_from_log($summary_log),
      'OK',
      'Information',
      false
    )
  rescue StandardError => e
    report "WARNING: Could not open completion dialog: #{e.message}"
  end
end
# ============================================================================
# InfoAsset Manager UI Script
# Script: UI-UpdatePropertyFromRecentGeneralSurveys.rb
# Purpose: For each Property (or configured asset type), copy details from up to
#          the three most recent completed General Surveys linked via the default
#          relationship (general_surveys / asset_id + asset_type).
#          date_completed → user_date_1, user_date_2, user_date_3 (oldest→newest
#          among those three). Survey notes → asset notes with a header per survey.
# Run from: Network > Run Ruby Script
# ============================================================================

require 'date'

startingTime = Process.clock_gettime(Process::CLOCK_MONOTONIC)

net = WSApplication.current_network
if net.nil?
  WSApplication.message_box(
    "No open network found.\n\nOpen a Collection Network, then run via Network > Run Ruby Script.",
    'OK', '!', false
  )
  raise 'abort'
end

# ---------------------------------------------------------------------------
# Configuration — adjust if your scenario uses another asset type.
# ---------------------------------------------------------------------------
ASSET_TABLE   = 'cams_property'
SURVEY_TABLE  = 'cams_general_survey'
MAX_SURVEYS   = 3
USER_DATE_FIELDS = %w[user_date_1 user_date_2 user_date_3].freeze
NOTES_FIELD      = 'notes'
COMPLETED_FIELD  = 'date_completed'

ASSET_TYPE_MAP = {
  'cams_property' => 'cams_property',
  'property'      => 'cams_property'
}.freeze

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def non_blank?(value)
  !value.nil? && !value.to_s.strip.empty?
end

def relationship_name_for_survey(survey_table)
  return nil if survey_table.start_with?('cams__')

  base = survey_table.sub(/^cams_/, '').sub(/_survey$/, '')
  "#{base}_surveys"
end

def table_field_names(table_info)
  table_info.fields.map { |f| f.name }
rescue StandardError
  []
end

def table_has_field?(row_object, field_name)
  table_field_names(row_object.table_info).include?(field_name)
rescue StandardError
  row_object.respond_to?(field_name)
end

def asset_type_matches_table?(survey_type, asset_table)
  return true if survey_type.to_s.strip.casecmp?(asset_table)

  mapped = ASSET_TYPE_MAP[survey_type.to_s.strip.downcase]
  !mapped.nil? && mapped == asset_table
end

def survey_date_completed(survey)
  survey[COMPLETED_FIELD]
rescue StandardError
  nil
end

def survey_is_completed?(survey)
  !survey_date_completed(survey).nil?
end

def compare_by_date_completed(left, right)
  left_d  = survey_date_completed(left)
  right_d = survey_date_completed(right)
  return 0  if left_d.nil? && right_d.nil?
  return -1 if left_d.nil?
  return 1  if right_d.nil?

  cmp = left_d <=> right_d
  return cmp unless cmp.zero?

  left.id.to_s <=> right.id.to_s
end

def format_completed_date(survey)
  value = survey_date_completed(survey)
  return '' if value.nil?

  value.strftime('%Y-%m-%d') rescue value.to_s
end

def surveys_from_default_relationship(asset, survey_table, surveys_by_asset_id)
  rel    = relationship_name_for_survey(survey_table)
  found  = []
  asset_id = asset.id.to_s

  if surveys_by_asset_id.key?(asset_id)
    surveys_by_asset_id[asset_id].each { |s| found << s }
  end

  return found.uniq { |s| s.id.to_s } if rel.nil?

  begin
    if asset.respond_to?(rel)
      linked = asset.send(rel)
      if linked.respond_to?(:each)
        linked.each { |s| found << s unless s.nil? }
      elsif !linked.nil?
        found << linked
      end
    end
  rescue StandardError
    # Relationship not available on this asset type.
  end

  begin
    nav = asset.navigate(rel)
    nav.each { |s| found << s unless s.nil? } if nav.respond_to?(:each)
  rescue StandardError
    # navigate not available.
  end

  found.uniq { |s| s.id.to_s }
end

def build_notes_from_surveys(surveys_oldest_first)
  sections = []

  surveys_oldest_first.each do |survey|
    body = survey.notes.to_s.strip
    next if body.empty?

    header = "General Survey: #{survey.id} (Date Completed: #{format_completed_date(survey)}):"
    sections << "#{header}\r\n#{body}"
  end

  sections.join("\r\n\r\n")
end

# ---------------------------------------------------------------------------
# Validate tables / fields
# ---------------------------------------------------------------------------

begin
  asset_field_names  = net.table(ASSET_TABLE).fields.map(&:name)
  survey_field_names = net.table(SURVEY_TABLE).fields.map(&:name)
rescue StandardError => e
  puts "ERROR: Could not read table schema — #{e.message}"
  raise 'abort'
end

unless survey_field_names.include?(COMPLETED_FIELD)
  puts "ERROR: Survey table '#{SURVEY_TABLE}' has no '#{COMPLETED_FIELD}' field."
  raise 'abort'
end

USER_DATE_FIELDS.each do |f|
  unless asset_field_names.include?(f)
    puts "ERROR: Asset table '#{ASSET_TABLE}' has no '#{f}' field."
    raise 'abort'
  end
end

unless asset_field_names.include?(NOTES_FIELD)
  puts "ERROR: Asset table '#{ASSET_TABLE}' has no '#{NOTES_FIELD}' field."
  raise 'abort'
end

# ---------------------------------------------------------------------------
# Prompt
# ---------------------------------------------------------------------------

val = WSApplication.prompt(
  'Run Options',
  [
    ['Run on', 'String', 'Selected Properties', nil, 'LIST', ['Whole Network', 'Selected Properties']],
    ['Property notes', 'String', 'Append', nil, 'LIST', ['Append', 'Overwrite']]
  ],
  false
)
exit if val.nil?

use_selection = val[0] == 'Selected Properties'
append_notes  = val[1] == 'Append'

# ---------------------------------------------------------------------------
# Index surveys by asset_id (default asset_id + asset_type link)
# ---------------------------------------------------------------------------

surveys_by_asset_id = Hash.new { |h, k| h[k] = [] }

net.row_objects(SURVEY_TABLE).each do |survey|
  next unless table_has_field?(survey, 'asset_type') && table_has_field?(survey, 'asset_id')
  next unless asset_type_matches_table?(survey.asset_type, ASSET_TABLE)

  asset_id = survey.asset_id.to_s.strip
  next if asset_id.empty?

  surveys_by_asset_id[asset_id] << survey
end

puts "Indexed #{surveys_by_asset_id.values.flatten.size} general survey(s) linked to #{ASSET_TABLE}."
puts "Run scope: #{use_selection ? 'selected properties' : 'whole network'}."
puts "Property notes: #{append_notes ? 'append to existing' : 'overwrite with survey notes'}."

# ---------------------------------------------------------------------------
# Process assets
# ---------------------------------------------------------------------------

assets = use_selection ? net.row_objects_selection(ASSET_TABLE) : net.row_objects(ASSET_TABLE)
updated = 0
skipped_no_survey_ids = []
skipped_no_completed = {}

net.transaction_begin

assets.each do |asset|
  related = surveys_from_default_relationship(asset, SURVEY_TABLE, surveys_by_asset_id)

  if related.empty?
    skipped_no_survey_ids << asset.id.to_s
    next
  end

  completed = related.select { |s| survey_is_completed?(s) }

  if completed.empty?
    asset_id = asset.id.to_s
    skipped_no_completed[asset_id] = related.sort_by { |s| s.id.to_s }.map { |s| s.id.to_s }
    next
  end

  newest_first = completed.sort { |a, b| compare_by_date_completed(b, a) }
  chosen       = newest_first.take(MAX_SURVEYS)
  oldest_first = chosen.sort { |a, b| compare_by_date_completed(a, b) }

  USER_DATE_FIELDS.each_with_index do |field_name, index|
    survey_for_slot = oldest_first[index]
    asset[field_name] = survey_for_slot.nil? ? nil : survey_date_completed(survey_for_slot)
  end

  new_notes = build_notes_from_surveys(oldest_first)
  unless new_notes.empty?
    existing_notes = asset[NOTES_FIELD].to_s
    asset[NOTES_FIELD] = if append_notes && !existing_notes.strip.empty?
                           "#{existing_notes.rstrip}\r\n\r\n#{new_notes}"
                         else
                           new_notes
                         end
  end
  asset.write

  survey_log = oldest_first.map { |s| "#{s.id} (#{format_completed_date(s)})" }.join(', ')
  puts "Updated #{ASSET_TABLE} '#{asset.id}' from #{oldest_first.size} survey(s) [#{survey_log}]."

  newest_first.drop(MAX_SURVEYS).sort_by { |s| s.id.to_s }.each do |survey|
    puts "  Related survey not used: #{survey.id} (#{format_completed_date(survey)}, older completed)"
  end

  related.reject { |s| survey_is_completed?(s) }.sort_by { |s| s.id.to_s }.each do |survey|
    puts "  Related survey not completed: #{survey.id} (#{COMPLETED_FIELD} not set)"
  end

  updated += 1
end

net.transaction_commit

endingTime = Process.clock_gettime(Process::CLOCK_MONOTONIC)
elapsed    = endingTime - startingTime

puts "\nDone. #{updated} asset(s) updated."

puts "\n#{skipped_no_completed.size} asset(s) had related survey(s) but none with #{COMPLETED_FIELD} set:"
skipped_no_completed.keys.sort.each do |asset_id|
  survey_ids = skipped_no_completed[asset_id]
  survey_ids.each do |survey_id|
    puts "  #{asset_id}: Related survey not completed: #{survey_id} (#{COMPLETED_FIELD} not set)"
  end
end

puts "\n#{skipped_no_survey_ids.size} asset(s) had no related general survey(s):"
skipped_no_survey_ids.sort.each { |id| puts "  #{id}" }

puts "\nTime taken: #{Time.at(elapsed).utc.strftime('%H:%M:%S')}"
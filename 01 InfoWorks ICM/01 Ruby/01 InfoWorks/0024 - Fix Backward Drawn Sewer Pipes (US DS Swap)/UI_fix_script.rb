# Backward-Drawn Sewer Pipe Fix (InfoWorks hw_* UI script)
#
# Applies the fix identified by UI_audit_script.rb. For each currently
# SELECTED hw_conduit, independently re-checks the backward-direction trace
# (does not blindly trust stale selection state), and for every conduit
# still classified as backward:
#   - Swaps us_node_id / ds_node_id (resolving any link ID conflict, since
#     an InfoWorks conduit ID is us_node_id + '.' + link_suffix)
#   - Reverses the point_array geometry so the digitized line direction
#     matches the corrected flow direction
#   - Flags the changed Node ID fields with 'ADSK'
#
# us_invert / ds_invert are NEVER modified by this script, for any conduit.
# See README.md.
#
# Per-end hydraulic fields (us/ds_headloss_type, us/ds_headloss_coeff,
# us/ds_settlement_eff) are intentionally NOT swapped - see README.md.
#
# Run UI_audit_script.rb first, review/adjust the GeoPlan selection, then
# run this script. Changes are applied inside a network transaction and a
# confirmation prompt is shown before anything is written.

# `load` (not `require`) so edits to the shared lib always take effect -
# ICM reuses one Ruby process across script runs within a session, and
# `require` would otherwise keep serving a stale cached copy.
load File.join(File.dirname(WSApplication.script_file), 'lib_backward_pipe_trace.rb')

FLAG_VALUE = 'ADSK'
LINK_TABLES_FOR_ID_CONFLICTS = %w[hw_conduit hw_pump hw_orifice hw_weir].freeze

# True when `proposed_id` is already used by a different object than the
# one currently being renamed (`current_id`), across every link table.
def id_conflict?(net, proposed_id, current_id)
  LINK_TABLES_FOR_ID_CONFLICTS.each do |table|
    begin
      existing = net.row_object(table, proposed_id)
      return true if existing && existing.id != current_id
    rescue StandardError
      # No object found in this table with that ID - not a conflict.
    end
  end
  false
end

# InfoWorks conduit IDs are `us_node_id + '.' + link_suffix`. Changing
# us_node_id can collide with another link's ID; resolve by trying the
# existing suffix first, then 1-9, then A-Z (pattern reused from
# "0056 - Assign Node IDs by Link Geometry").
#
# Returns the suffix to use, or nil if no free suffix could be found.
def resolve_link_suffix(net, conduit, new_us_node_id)
  original_suffix = conduit.link_suffix
  current_id = conduit.id

  # Defensive: a blank/nil suffix is not expected for hw_conduit, but if it
  # occurs, skip conflict resolution rather than build a malformed ID.
  return original_suffix if original_suffix.nil? || original_suffix.to_s.empty?

  proposed_id = "#{new_us_node_id}.#{original_suffix}"
  return original_suffix unless id_conflict?(net, proposed_id, current_id)

  possible_suffixes = ('1'..'9').to_a + ('A'..'Z').to_a
  possible_suffixes.each do |candidate|
    next if candidate == original_suffix

    candidate_id = "#{new_us_node_id}.#{candidate}"
    return candidate unless id_conflict?(net, candidate_id, current_id)
  end

  nil
end

catch(:stop) do
  net = WSApplication.current_network
  if net.nil?
    WSApplication.message_box('No network is open. Open a network and run again.', 'OK', 'Stop', false)
    throw :stop
  end

  selected = net.row_objects_selection('hw_conduit')
  if selected.empty?
    WSApplication.message_box(
      "No conduits are selected.\n\n" \
      'Run UI_audit_script.rb first, review the GeoPlan selection of candidate backward pipes, ' \
      'then run this script.',
      'OK', 'Stop', false
    )
    throw :stop
  end

  reference_ids = resolve_reference_node_ids(net)
  if reference_ids.empty?
    WSApplication.message_box(
      "No outfalls found.\n\n" \
      "Select known-correct outfalls, or ensure node_type = 'Outfall' exists on at least one " \
      'node, then run the audit script again.',
      'OK', 'Stop', false
    )
    throw :stop
  end

  adjacency = build_conduit_adjacency(net)
  hop_map = bfs_hop_counts_from_outfalls(adjacency, reference_ids)

  plan = []
  skipped = []

  selected.each do |conduit|
    result = classify_conduit(conduit, hop_map)

    unless result[:category] == :backward
      skipped << { id: conduit.id, reason: "re-check classified as '#{result[:category]}' (not backward) - skipped" }
      next
    end

    plan << {
      conduit: conduit,
      old_us_node_id: conduit.us_node_id,
      old_ds_node_id: conduit.ds_node_id,
      new_us_node_id: result[:new_us_node_id],
      new_ds_node_id: result[:new_ds_node_id],
      category: result[:category]
    }
  end

  if plan.empty?
    lines = ["None of the #{selected.length} selected conduit(s) are still classified as backward."]
    skipped.first(10).each { |s| lines << "#{s[:id]}: #{s[:reason]}" }
    WSApplication.message_box(lines.join("\n"), 'OK', 'Information', false)
    throw :stop
  end

  preview_lines = []
  preview_lines << "Selected conduits: #{selected.length}"
  preview_lines << "Conduits to fix:    #{plan.length}"
  preview_lines << "Skipped:            #{skipped.length}"

  confirm = WSApplication.message_box(
    "#{preview_lines.join("\n")}\n\n" \
    "Apply these changes? US/DS node IDs and pipe geometry will be reversed, and the changed " \
    "Node ID fields will be flagged '#{FLAG_VALUE}'.",
    'YesNo', '?', false
  )
  throw :stop unless confirm == 'Yes'

  fixed = 0
  node_id_flagged = 0
  errors = []

  net.transaction_begin
  begin
    plan.each do |p|
      conduit = p[:conduit]

      begin
        new_suffix = resolve_link_suffix(net, conduit, p[:new_us_node_id])
        if new_suffix.nil?
          errors << "#{conduit.id}: could not find a free link suffix - skipped"
          next
        end

        conduit.link_suffix = new_suffix if new_suffix != conduit.link_suffix

        conduit.us_node_id = p[:new_us_node_id]
        conduit.ds_node_id = p[:new_ds_node_id]
        conduit.us_node_id_flag = FLAG_VALUE
        conduit.ds_node_id_flag = FLAG_VALUE
        node_id_flagged += 1

        point_array = conduit.point_array
        conduit.point_array = reverse_point_array(point_array) unless point_array.nil? || point_array.empty?

        conduit.write
        fixed += 1
      rescue StandardError => e
        errors << "#{conduit.id}: #{e.message}"
      end
    end

    if fixed.zero?
      net.transaction_rollback
    else
      net.transaction_commit
    end
  rescue StandardError => e
    net.transaction_rollback
    WSApplication.message_box("Fix failed: #{e.message}", 'OK', 'Stop', false)
    throw :stop
  end

  summary = []
  summary << "Fixed #{fixed} of #{plan.length} planned conduit(s)."
  summary << "Node ID flag ('#{FLAG_VALUE}') applied to: #{node_id_flagged}"
  summary << "Skipped before planning: #{skipped.length}" if skipped.any?
  errors.first(10).each { |msg| summary << "Error: #{msg}" }
  summary << '...' if errors.length > 10

  WSApplication.message_box(summary.join("\n"), 'OK', 'Information', false)
end

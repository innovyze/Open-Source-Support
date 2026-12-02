# Backward-Drawn Sewer Pipe Audit (InfoWorks hw_* UI script)
#
# Traces the network from Outfall nodes (or a user-selected reference set)
# to find hw_conduit pipes whose us_node_id/ds_node_id were swapped by
# backward GIS digitizing (see README.md for the full algorithm).
#
# This script is READ-ONLY - it does not modify any field. It selects every
# trace-confirmed backward conduit on the GeoPlan, prints a summary count,
# and lists any ambiguous/undetermined conduits (which are not selected and
# need manual review) so you can review/adjust the selection before running
# UI_fix_script.rb.
#
# Run from the ICM UI with a network open. Optionally select known-correct
# outfalls on the GeoPlan first; otherwise every node with
# node_type == 'Outfall' is used automatically.

# `load` (not `require`) so edits to the shared lib always take effect -
# ICM reuses one Ruby process across script runs within a session, and
# `require` would otherwise keep serving a stale cached copy.
load File.join(File.dirname(WSApplication.script_file), 'lib_backward_pipe_trace.rb')

catch(:stop) do
  net = WSApplication.current_network
  if net.nil?
    WSApplication.message_box('No network is open. Open a network and run again.', 'OK', 'Stop', false)
    throw :stop
  end

  reference_ids = resolve_reference_node_ids(net)
  if reference_ids.empty?
    WSApplication.message_box(
      "No outfalls found.\n\n" \
      "Select one or more known-correct outfalls on the GeoPlan before running this script, " \
      "or ensure at least one node has node_type = 'Outfall'.",
      'OK', 'Stop', false
    )
    throw :stop
  end

  adjacency = build_conduit_adjacency(net)
  hop_map = bfs_hop_counts_from_outfalls(adjacency, reference_ids)
  results = classify_all_conduits(net, hop_map)

  counts = Hash.new(0)
  results.each { |r| counts[r[:category]] += 1 }

  backward = results.select { |r| r[:category] == :backward }
  ambiguous = results.select { |r| r[:category] == :ambiguous }
  undetermined = results.select { |r| r[:category] == :undetermined }

  net.clear_selection
  backward.each do |r|
    r[:conduit].selected = true
    r[:conduit].write
  end

  # Build (label, value) pairs and pad so the numbers line up in a column,
  # regardless of how long each label is - plain fixed spacing in the
  # source doesn't survive the message box's proportional font.
  summary_rows = [
    ['Outfalls used:', reference_ids.length],
    ['Conduits scanned:', results.length],
    ['  OK (direction consistent):', counts[:ok]],
    ['  Backward (selected on GeoPlan):', counts[:backward]],
    ['  Ambiguous (loop or parallel path):', counts[:ambiguous]],
    ['  Undetermined (no outfall path):', counts[:undetermined]],
    ['  Excluded (Pressure/ForceMain):', counts[:excluded_pressure]]
  ]
  label_width = summary_rows.map { |label, _| label.length }.max
  summary_lines = summary_rows.map { |label, value| "#{label.ljust(label_width)} #{value}" }

  puts '=' * 110
  puts 'Backward-Drawn Sewer Pipe Audit'
  puts '=' * 110
  puts summary_lines.join("\n")

  if ambiguous.empty?
    puts '-' * 110
    puts 'No ambiguous conduits found.'
  else
    puts '-' * 110
    puts 'Ambiguous conduits (loop or parallel path to the outfall - not auto-selected, review manually):'
    puts '-' * 30
    ambiguous.each { |r| puts r[:conduit].id }
  end

  unless undetermined.empty?
    puts '-' * 110
    puts 'Undetermined conduits (no outfall path from US or DS node):'
    puts '-' * 30
    undetermined.each { |r| puts r[:conduit].id }
  end

  puts '=' * 110

  message = "Audit complete.\n\n" \
    "#{summary_lines.join("\n")}\n\n" \
    'Review the GeoPlan selection (deselect anything that should not be auto-fixed), then run ' \
    "UI_fix_script.rb.\n\n" \
    'See Output window for the ambiguous/undetermined conduit list.'

  WSApplication.message_box(message, 'OK', 'Information', false)
end

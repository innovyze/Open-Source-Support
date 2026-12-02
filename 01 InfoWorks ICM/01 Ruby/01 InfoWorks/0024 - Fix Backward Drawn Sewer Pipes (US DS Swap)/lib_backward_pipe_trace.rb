# Backward-Drawn Sewer Pipe Trace - shared helper library (InfoWorks hw_*)
#
# Required by both UI_audit_script.rb and UI_fix_script.rb so the two
# scripts always use identical detection/classification logic.
#
# See README.md for the full algorithm explanation. Summary:
#
# 1. Build an UNDIRECTED adjacency graph of hw_node connectivity from every
#    hw_conduit's (us_node_id, ds_node_id) pair - direction is intentionally
#    ignored, since that is exactly what may be wrong.
# 2. Run a multi-source breadth-first search from known-correct outfalls
#    (every Outfall-type node, or a user GeoPlan selection override) to get
#    each node's hop-count (number of conduits) to the nearest outfall.
# 3. For each conduit, only trust the comparison when the two ends' hop
#    counts differ by exactly 1 (a normal tree edge). If the recorded
#    upstream end is closer to the outfall than the downstream end, the
#    pipe direction is backward.

OUTFALL_NODE_TYPE = 'outfall'
PRESSURE_SOLUTION_MODELS = %w[pressure forcemain].freeze

# Build { node_id => [[other_node_id, conduit], ...] } from every hw_conduit.
# Conduits with a missing/blank us_node_id or ds_node_id are skipped (they
# cannot be placed in the graph).
def build_conduit_adjacency(net)
  adjacency = Hash.new { |h, k| h[k] = [] }

  net.row_objects('hw_conduit').each do |conduit|
    us_id = conduit.us_node_id
    ds_id = conduit.ds_node_id
    next if us_id.nil? || ds_id.nil? || us_id.to_s.strip.empty? || ds_id.to_s.strip.empty?

    adjacency[us_id] << [ds_id, conduit]
    adjacency[ds_id] << [us_id, conduit]
  end

  adjacency
end

# Multi-source BFS across the undirected adjacency graph, seeded from every
# outfall ID in reference_node_ids at a hop-count of 0.
#
# Returns { node_id => hop_count_to_nearest_outfall }. Nodes that are not
# reachable from any outfall are absent from the returned Hash.
def bfs_hop_counts_from_outfalls(adjacency, reference_node_ids)
  hops = {}
  queue = []

  reference_node_ids.each do |node_id|
    next if node_id.nil? || hops.key?(node_id)

    hops[node_id] = 0
    queue << node_id
  end

  until queue.empty?
    current_id = queue.shift
    current_hops = hops[current_id]

    adjacency[current_id].each do |other_id, _conduit|
      next if hops.key?(other_id)

      hops[other_id] = current_hops + 1
      queue << other_id
    end
  end

  hops
end

# Resolve the outfall (seed) node IDs used for the trace:
# - If the user has nodes selected on the GeoPlan, use those. This lets the
#   user explicitly control which outfalls seed the trace (e.g. to exclude
#   a minor overflow outfall - just pre-select only the primary outfall(s)
#   before running the audit script).
# - Otherwise, auto-detect every hw_node with node_type == 'Outfall'.
def resolve_reference_node_ids(net)
  selected_ids = []
  net.row_objects_selection('hw_node').each do |node|
    selected_ids << node.node_id unless node.node_id.nil?
  end
  return selected_ids unless selected_ids.empty?

  outfall_ids = []
  net.row_objects('hw_node').each do |node|
    next if node.node_id.nil?

    outfall_ids << node.node_id if node.node_type.to_s.downcase == OUTFALL_NODE_TYPE
  end
  outfall_ids
end

# True when a reverse (negative) gradient is expected/legitimate for this
# conduit's solution model and should not be treated as evidence of a
# backward-drawn pipe (domain exception - see Lessons_Learned.md).
def pressure_or_forcemain?(conduit)
  model = conduit.solution_model
  return false if model.nil?

  PRESSURE_SOLUTION_MODELS.include?(model.to_s.downcase)
end

# Classify a single conduit against the hop-count map produced by
# bfs_hop_counts_from_outfalls.
#
# Returns a Hash with:
#   :conduit                - the row object passed in
#   :us_hops / :ds_hops     - hop-counts to the nearest outfall used for the
#                              comparison (may be nil)
#   :category               - one of :ok, :backward, :ambiguous, :undetermined,
#                              :excluded_pressure
#   :new_us_node_id / :new_ds_node_id
#                           - proposed node IDs if this conduit is fixed
#                             (only set when :category == :backward)
#
# Direction (:category == :backward vs :ok/:ambiguous/:undetermined) is
# decided purely by the trace. Invert values are never inspected or
# modified by this tool for any category - see README.md for why.
def classify_conduit(conduit, hop_map)
  us_id = conduit.us_node_id
  ds_id = conduit.ds_node_id
  us_hops = hop_map[us_id]
  ds_hops = hop_map[ds_id]

  result = {
    conduit: conduit,
    us_hops: us_hops,
    ds_hops: ds_hops,
    new_us_node_id: nil,
    new_ds_node_id: nil
  }

  if us_hops.nil? || ds_hops.nil?
    result[:category] = :undetermined
    return result
  end

  # Only trust a normal tree edge (hop-counts differ by exactly 1). Equal
  # hop-counts (0) or a delta > 1 both indicate a loop / cross-connection /
  # parallel path where hop-count cannot reliably establish direction.
  delta = (us_hops - ds_hops).abs
  if delta != 1
    result[:category] = :ambiguous
    return result
  end

  unless us_hops < ds_hops
    result[:category] = :ok
    return result
  end

  # Recorded upstream end is closer to the outfall than the downstream end
  # -> direction is backward.
  result[:new_us_node_id] = ds_id
  result[:new_ds_node_id] = us_id

  if pressure_or_forcemain?(conduit)
    result[:category] = :excluded_pressure
    return result
  end

  result[:category] = :backward
  result
end

# Convenience: classify every hw_conduit in the network.
# Returns an Array of classification Hashes (see classify_conduit).
def classify_all_conduits(net, hop_map)
  results = []
  net.row_objects('hw_conduit').each do |conduit|
    results << classify_conduit(conduit, hop_map)
  end
  results
end

# Reverse a flat point_array [x1, y1, x2, y2, ...] by (x, y) PAIR order, not
# by naively reversing the flat array (which would also flip x and y within
# each pair). Returns a new Array; does not mutate the input.
def reverse_point_array(point_array)
  return point_array if point_array.nil? || point_array.empty?

  pairs = point_array.each_slice(2).to_a
  pairs.reverse.flatten
end

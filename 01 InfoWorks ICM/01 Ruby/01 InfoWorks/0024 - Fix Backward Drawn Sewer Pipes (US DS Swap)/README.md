# Fix Backward-Drawn Sewer Pipes (US/DS Swap)

InfoWorks (`hw_*`) UI scripts to find and fix sewer pipes that were drawn backward in GIS. When a pipe is digitized backward, ICM imports its `us_node_id`/`ds_node_id` swapped relative to the real flow direction.

## Overview

Two companion scripts:

1. **[UI_audit_script.rb](UI_audit_script.rb)** - read-only. Traces the network, selects every trace-confirmed backward pipe on the GeoPlan, and prints a summary count plus a list of any ambiguous/undetermined conduits that need manual review.
2. **[UI_fix_script.rb](UI_fix_script.rb)** - acts only on the (reviewed) GeoPlan selection. Swaps the US/DS node IDs and pipe geometry, and flags the changed fields. **It never modifies** `us_invert`**/**`ds_invert` — see below.

Both scripts share [lib_backward_pipe_trace.rb](lib_backward_pipe_trace.rb) so detection logic can never drift between the audit and fix steps.

## How backward pipes are detected

A backward-drawn pipe's own `us_node_id`/`ds_node_id` fields can't be checked against themselves — you need an independent reference for "which way is downstream."

1. Build an **undirected** adjacency graph of node connectivity from every `hw_conduit`'s `(us_node_id, ds_node_id)` pair - direction is ignored, since that's exactly what may be wrong.
2. Run a multi-source breadth-first search (BFS) from the outfalls to get each node's hop-count to the nearest outfall:
   - By default, every `hw_node` with `node_type == 'Outfall'`.
   - If you select nodes on the GeoPlan before running the audit script, your selection is used instead. This also lets you **exclude** a minor/overflow-only outfall from seeding the trace — just select only the primary outfall(s).
3. For each conduit, compare the hop-count of its `us_node_id` end against its `ds_node_id` end:
   - **Only trust a normal tree edge**: the two end hop-counts must differ by exactly **1**. Correct pipes have the upstream end farther from the outfall than the downstream end.
   - Upstream end closer to the outfall than downstream (with a delta of 1) → **direction is reversed**.
   - A hop-count delta of **0** (equal) or **>1** means hop-count can't reliably establish direction here (see "Multiple outfalls and loops" below) → classified `ambiguous` - both ends ARE reachable from an outfall, but the comparison itself is untrustworthy (a loop or parallel path) → left for manual review, not auto-fixed.
   - Either end **not reachable from any outfall at all** (no path exists) → `undetermined` → manual review. This is a disconnected/isolated part of the network.

### Multiple outfalls and loops

The BFS is multi-source, so multiple outfalls / drainage basins are handled automatically for a purely dendritic network - each basin's nodes get hop-count to their own nearest outfall, and every edge's two endpoints differ by exactly 1 regardless of how many outfalls exist.

**This tool is not well-suited to complex, looped systems with multiple interconnected outfalls.** The failure mode isn't "multiple outfalls" by itself - it's **loops**: parallel relief sewers, CSO/overflow interconnections, cross-connected basins, or any network where more than one outfall can be reached from the same pipe by different routes. Across a loop, two connected nodes' shortest paths to an outfall can differ by 0 or by more than 1, because each side's shortest path may route around the loop differently. The hop-count-delta-must-equal-1 rule catches this and classifies those pipes `ambiguous` rather than fixing them with false confidence.

**In practice, the more interconnected the system (multiple outfalls that share loops, parallel pipes, or overflow cross-connections), the larger the** `ambiguous` **bucket will be, and the less of the network this tool can resolve automatically.** A combined or heavily looped collection system may leave a substantial fraction of backward pipes unclassified. Treat this tool as a first pass for such networks: review the `ambiguous` list carefully (see "Usage" below for how it's reported) and expect to trace and correct a meaningful number of pipes by hand, including rerunning the audit with different subsets of outfalls selected on the GeoPlan to try to further resolve particular loops. This tool does not attempt true network-flow or loop-aware routing - it is a simple hop-count heuristic, and loops are fundamentally outside what hop-count alone can resolve.

## Why inverts are not touched - only node IDs and geometry

Each pipe end is really a `(node_id, invert)` pair describing one physical end of the pipe. There is no mechanical way to tell, just by looking at a conduit, whether its invert values are already correctly attached to their node or were carried over from the wrong end during a bad import - that determination needs a modeler looking at the actual invert elevations and context (e.g. in the GeoPlan profile/long-section view).

So this tool only corrects what the trace can determine with confidence: which physical node each end of the pipe actually connects to. **Invert values are not inspected or modified**. If you also want to check for suspect inverts, that is a separate, independent check against `gradient`/invert elevations.

This is also why this tool doesn't just use ICM's built-in **"Reverse all selected links"** GeoPlan command: that command reverses `us_node_id`/`ds_node_id` *and* swaps `us_invert`/`ds_invert` together as a single operation, with no way to do the node-ID swap alone.`UI_fix_script.rb` reproduces the node-ID/geometry part of that command but deliberately leaves inverts out of it.

`point_array` (the pipe's digitized line geometry) is **always** reversed when a pipe's node IDs are fixed, by `(x,y)` pair order.

## Categories

| Category            | Meaning                                                                                                                                                        | Selected by audit script? | Fixable?                                                            |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------- | ------------------------------------------------------------------- |
| `ok`                | Trace direction matches recorded direction                                                                                                                     | No                        | N/A                                                                 |
| `backward`          | Trace confirms direction is reversed (hop-count delta exactly 1, upstream end closer to the outfall)                                                           | Yes                       | Yes - node IDs and geometry are swapped; inverts are left untouched |
| `ambiguous`         | Both ends reachable from an outfall, but hop-count delta is 0 or >1 — loop/parallel path                                                                       | No                        | No (manual review only)                                             |
| `undetermined`      | Either end not reachable from any outfall (disconnected)                                                                                                       | No                        | No (manual review only)                                             |
| `excluded_pressure` | Trace says reversed, but `solution_model` is `Pressure`/`ForceMain` (a reverse slope is expected/by design for these, so the trace result is less trustworthy) | No                        | N/A                                                                 |

## Usage

1. Open an InfoWorks network. Optionally select known-correct outfalls on the GeoPlan.
2. Run [UI_audit_script.rb](UI_audit_script.rb). It selects every `backward` conduit on the GeoPlan and prints a summary count, plus a list of any `ambiguous`/`undetermined` conduits, to the Output window.
3. **Review the selection on the GeoPlan.** Deselect any pipe you don't want auto-fixed.
4. Run [UI_fix_script.rb](UI_fix_script.rb). It re-runs the trace independently against the current selection, shows a preview, and asks for confirmation before writing anything.

## What gets changed and flagged

For each conduit the fix script actually applies:

- `us_node_id` / `ds_node_id` swapped (InfoWorks conduit `id` is `us_node_id + '.' + link_suffix`; a suffix conflict is resolved by trying the existing suffix, then `1`-`9`, then `A`-`Z`). **Because the conduit** `id` **is derived from** `us_node_id`**, the conduit's ID itself changes** (e.g. `MH032-168.1` becomes `MH032-169.1` once `MH032-169` is the new `us_node_id`) - any saved selection lists, scenario overrides, or external references that use the old conduit ID will need to be updated afterward.
- `us_node_id_flag` and `ds_node_id_flag` set to `ADSK`
- `point_array` reversed

`ADSK` is the default flag value; change `FLAG_VALUE` at the top of `UI_fix_script.rb` to match your organization's convention.

### Before / after example

GeoPlan long-section view of the same stretch of pipe, before and after running `UI_fix_script.rb`. Note the direction arrows above the profile: before the fix they point the wrong way on several links; after the fix they all point consistently downstream.

**Before** — several links have their `US node ID`/`DS node ID` backward relative to the actual flow direction shown by the ground profile:

![Before fix](images/before.png)

**After** — the `US node ID`/`DS node ID` for those links have been swapped to match the true flow direction, and the link IDs changed accordingly. The **blue-highlighted cells are the fields the fix script just flagged** `ADSK` (`us_node_id`/`ds_node_id`) - the invert level data are untouched:

![After fix](images/after.png)

## Limitations

- **Complex, looped systems with multiple interconnected outfalls are not well handled.** This tool uses a simple hop-count heuristic, not true network-flow or loop-aware routing. Parallel relief sewers, CSO/overflow interconnections, and cross-connected drainage basins all produce pipes the trace cannot confidently classify — those fall into `ambiguous` and are left for manual review rather than being auto-fixed. The more interconnected/looped the system, the larger that `ambiguous` bucket is likely to be, and the less of the network this tool can resolve on its own. See "Multiple outfalls and loops" above.
- **Non-conduit link types** (`hw_pump`, `hw_orifice`, `hw_weir`) are only used for connectivity/ID-conflict checks, never fixed - this tool targets gravity pipe conduits only.
- No Exchange/headless (`EX_script.rb`) variant is provided; both scripts are UI-only (dialogs via `WSApplication.message_box` require the ICM UI).

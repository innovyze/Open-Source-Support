# Select assets within selected subcatchment(s)
## Summary
This query selects all nodes and links that are spatially inside the currently selected subcatchment(s).

## How to run
1. In the network, select one or more subcatchments.
2. Run this query. It will replace the current node/link selection with the nodes and links found inside the selected subcatchment(s).

## How it works
1. Reads the IDs of the currently selected subcatchment(s) into a list variable, `$subcatchment_ids`.
2. Clears any existing node/link selection.
3. Opens an `inside` spatial search against all subcatchments, then selects nodes and links whose spatially-matched subcatchment ID is in `$subcatchment_ids`.
4. Closes the spatial search.

## Notes
The `inside` spatial search uses centroids as a heuristic to determine what is within the containing polygon, so results may not always include objects that only partially overlap a subcatchment boundary.

`cross` is not a substitute for `inside` here: nodes are point geometry, so they can never "cross" a polygon boundary and will never be selected under a `cross` search - only links (line geometry) can. If you want links that only partially overlap a subcatchment boundary in addition to fully-contained ones, run a second pass with `SPATIAL cross Network subcatchment;` against `[All Links]` only, and union the result with this query's node/link selection.

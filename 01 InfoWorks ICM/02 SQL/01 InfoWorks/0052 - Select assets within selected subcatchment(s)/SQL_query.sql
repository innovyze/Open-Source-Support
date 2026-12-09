//Object: All Nodes
//Spatial Search: blank

// Read IDs of currently selected subcatchment(s) into a list
LIST $subcatchment_ids STRING;
SELECT SELECTED DISTINCT subcatchment_id INTO $subcatchment_ids FROM Subcatchment;

// Clear any existing node/link selections
DESELECT FROM [All Nodes];
DESELECT FROM [All Links];

// Open an "inside" spatial search against all subcatchments, filter to the selected ones by ID
SPATIAL inside Network subcatchment;
SELECT FROM [All Nodes] WHERE MEMBER(spatial.subcatchment_id, $subcatchment_ids);
SELECT FROM [All Links] WHERE MEMBER(spatial.subcatchment_id, $subcatchment_ids);
SPATIAL NONE;

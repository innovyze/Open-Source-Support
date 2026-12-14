# InfoWorks ICM - Ruby Scripts

## Index

| ID     | Type       | Name                                                                  | Category                    |
| ------ | ---------- | --------------------------------------------------------------------- | --------------------------- |
| 0001   | UI & EX    | Decrease Manning's n roughness in all the river reaches               | Network Data Get            |
| 0002   | EX         | Scalar TSD via Exchange                                               | Database Data Set           |
| 0003   | UI & EX    | Find parent model group ID                                            | Database Data Get           |
| 0004   | UI & EX    | Connect subcatchment to nearest node                                  | Network Data Set            |
| 0005   | UI & EX    | Network Tracing                                                       | Network Data Analysis       |
| 0006   | EX         | Copy a run and set 'Working' flag                                     | Simulations Run             |
| 0007   | EX         | Running simulations                                                   | Simulations Run             |
| 0008   | UI & EX    | List all results fields in a simulation                               | Network Data Get            |
| 0009   | EX         | Export binary results                                                 | Network Data Export         |
| 0010   | UI         | Create selection list of reverse slope pipes                          | Network Data Get            |
| 0011   | UI & EX    | Find root model group                                                 | Database Get                |
| 0012   | UI & EX    | Export node and conduit tables to CSV and MIF                         | Network Data Export         |
| 0013   | UI         | Set subcatchment drying time and commit changes                       | Network Data Set            |
| 0014   | UI & EX    | Find all flags in all objects of a network model                      | Network Data Get            |
| 0015   | UI & EX    | Import or export RTC to txt                                           | Network RTC Bin             |
| 0016   | UI & EX    | Example ODEC callback scripts                                         | Network Data Export         |
| 0017   | UI & EX    | Create a node from polygon boundary                                   | Network Data Set            |
| 0018   | UI & EX    | Checking conveyance using Ruby                                        | Network Data Analysis       |
| 0019   | UI & EX    | River reach bank spacing                                              | Network Data Get            |
| 0020   | UI & EX    | Set river reach section ends to bank level                            | Network Data Set            |
| 0021   | UI & EX    | Populate conduit inverts with cross section elevations                | Network Data Set            |
| 0022   | UI & EX    | Output CSV of calcs based on subcatchment data                        | Network Data Get            |
| 0023   | TBC        | Import ground model                                                   | Network Data Import         |
| 0024   | UI         | Fix Backward Drawn Sewer Pipes (US/DS Swap)                           | Network Data Analysis       |
| 0025   | EX         | Recursively find model network                                        | Database Data Get           |
| 0026   | UI & EX    | Export to geodatabase                                                 | Network Data Export         |
| 0027   | UI & EX    | Copy a subcatchment and rename it                                     | Network Data Set            |
| 0028   | UI & EX    | Percentage change in runoff surfaces upstream node into new scenario  | Network Data Set            |
| 0029   | —          | *(placeholder - unused)*                                              | —                           |
| 0030   | UI & EX    | Maintain only first and last river reach sections                     | Network Data Set            |
| 0031   | UI & EX    | Replace flag in all objects in a model network                        | Network Data Set            |
| 0032   | UI & EX    | List complete database objects contents                               | Network Data Get            |
| 0033   | EX         | Export a tree object file                                             | Database Data Export        |
| 0034   | EX         | Check simulation status                                               | Simulations Data Get        |
| 0035   | EX         | Copy data between Databases                                           | Database Data Export        |
| 0036   | UI & EX    | Export CSV with QM results from UI                                    | Simulations Data Get        |
| 0037   | EX         | Rerunning existing simulation                                         | Simulations Run             |
| 0038   | EX         | Querying simulation objects                                           | Simulations Data Get        |
| 0039   | UI & EX    | Calculate subcatchment areas in all nodes upstream a node             | Network Data Analysis       |
| 0040   | UI & EX    | Create a new selection list using a SQL query                         | Network Data Analysis       |
| 0041   | UI & EX    | Minimum and maximum elevation of river reach section at node          | Network Data Get            |
| 0042   | UI         | Running an Exchange script from the UI                                | System Automation           |
| 0043   | UI         | Get results from all timesteps                                        | Simulations Data Get        |
| 0044   | UI         | Trace current network family in database tree                         | Database Data Get           |
| 0045   | UI         | Clear SUDS from subcatchments                                         | Network Data Set            |
| 0046   | UI         | Output SUDS control as CSV                                            | Network Data Get            |
| 0047   | UI         | Select bifurcation links                                              | Network Data Get            |
| 0048   | —          | *(placeholder - unused)*                                              | —                           |
| 0049   | EX         | Extract river reach results                                           | Network Data Get            |
| 0050   | UI & EX    | Assign subcatchment to nearest 'Storage' type node                    | Network Data Get            |
| 0051   | EX         | Interactive Exchange in VS Code                                       | Developer Tools             |
| 0052   | UI         | Select flow path between two nodes                                    | Network Data Get            |
| 0053   | UI         | Import cross section data from CSV                                    | Network Data Get            |
| 0054   | UI         | Change subcatchment boundaries to a polygon                           | Network Data Set            |
| 0055   | UI         | Scenario maker - adds ten user defined names                          | Network Data Set            |
| 0056   | UI         | Assign Node IDs by Link Geometry                                      | Network Data Set            |
| 0057   | UI         | Select header nodes                                                   | Network Data Get            |
| 0058   | UI         | Select bifurcation nodes                                              | Network Data Get            |
| 0059   | UI         | Select dry pipes                                                      | Network Data Get            |
| 0060   | UI         | InfoSewer to InfoWorks ICM Conversion Tools                           | Network Data Import         |
| 0061   | UI         | Transfer conduit user defined headloss parameters between networks    | Network Data Set            |
| 0062   | UI         | Export simulation results to CSV                                      | Network Data Set            |
| 0063   | UI         | Scenario Maker (Names Only)                                           | Network Data Set            |
| 0064   | UI         | Trace Upstream of Selected Nodes                                      | Network Data Get            |
| 0065   | UI         | GIS Export of Data Tables                                             | Network Data Get            |
| 0066   | UI         | Export User Fields to CSV with User Name                              | Network Data Get            |
| 0067   | UI         | Set SWMM5 Buildup Washoff for HW_Subcatchments                        | Network Data Get            |
| 0068   | UI         | Change All Node, Subs and Link IDs                                    | Network Data Get            |
| 0069   | EX         | Exporting and Importing Event Files                                   | Database Data Export/Import |
| 0070   | UI         | Create selection list from CSV                                        | Database Data Import        |
| 0071   | UI         | Run Python Scripts from UI                                            | Network Data Get            |
| 0072   | UI         | Access link geometry data                                             | Network Data Get            |
| 0073   | UI         | Populate storage array data                                           | Network Data Get            |
| 0074   | UI         | Remove bank line Z values that don't match cross section line ends    | Network Data Set            |
| 0075   | UI         | Find the longest upstream path of the selected node                   | Network Data Analysis       |
| 0076   | UI         | Bulk delete existing scenarios                                        | Network Data Set            |
| 0077   | UI         | Convert Polygon to Mesh level zone                                    | Network Data Set            |
| 0078   | UI         | Earthworks Cost Estimator for Pipes and Storage                       | Network Data Analysis       |
| 0079   | UI         | Trace all flow paths to downstream nodes                              | Network Data Analysis       |
| 0080   | EX         | Create clean copy of Network                                          | Database Data Set           |
| 0081   | EX         | Batch Copy Group Data                                                 | Database Data Set           |
| 0082   | UI         | Channel and River Volume                                              | Network Data Analysis       |
| 0083   | EX         | ODEC Export Subcatchments                                             | Network Data Export         |
| 0084   | EX         | Export Import Rainfall Events via RED files                           | Database Data Export        |
| 0085   | UI         | Graphs Syntax                                                         | Developer Tools             |
| 0086   | EX         | Create a Mesh                                                         | Network Data Set            |
| 0087   | UI         | Graph Subcatchment Results                                            | Simulations Data Get        |
| 0088   | UI         | Clash Detection Between Networks                                      | Network Data Analysis       |
| 0089   | UI         | Check all Regulators are in RTC                                       | Network Data Analysis       |
| 0090   | UI & EX    | Export Network Schema to CSV                                          | Network Data Export         |
| 0091   | EX         | Network Validation                                                    | Network Data Analysis       |
| 0092   | UI         | Compare Model Results to Sensor Data                                  | Simulations Data Get        |
| 0093   | EX         | Update Run to Latest Network Commit                                   | Simulations Run             |
| 0094   | EX         | Audit fixed runoff surfaces                                           | Network Data Analysis       |
| 0095   | UI         | Database Working and Results Folder Report                            | System Automation           |
| 0096   | UI         | TVD & Simulation Summary Plots & CSV Export                           | Simulations Data Get        |
| 0097   | UI         | Storage and Pond node audit and correction                            | Network Data Analysis       |
| 0098   | UI         | Flow Survey Data Importer                                             | Network Data Analysis       |
| 0099   | EX         | Cloud simulation result download and open                             | Simulations Data Get        |
| 0100   | EX         | Batch update databases to latest version                              | System Automation           |
| 0101   | UI & EX    | Diagnostic Log Top 10 Fail and Unconverge Objects                     | Simulations Data Get        |
| ------ | ---------- | --------------------------------------------------------------------- | -----------------------     |

### Descriptions

* Field `Type`:
  * `UI & EX` - Script can be ran in either UI or ICM Exchange
  * `UI` - Script is designed to run in the UI only
  * `EX` - Script is designed to run in the ICM Exchange only
  * `TBC` - Requires assessment from a maintainer
* Field `Category`:
  * `Network Data Bin`      - Reading raw binary data from the network. Makes no attempt to parse data.
  * `Network Data Get`      - Reading useful data from a network
  * `Network Data Set`      - Writing data to a network
  * `Network Data Export`   - Export network data to a file
  * `Network Data Import`   - Import network data from a file
  * `Network Data Analysis` - Related to tracing through a network or checking for specific conditions. These examples are more like final products.
  * `Database Data Bin`     - Reading raw binary data from the database. Makes no attempt to parse data.
  * `Database Data Get`     - Reading useful data from a database
  * `Database Data Set`     - Writing data to a database
  * `Database Data Export`  - Export database data to a file
  * `Database Data Import`  - Import database data from a file
  * `Network RTC Bin`       - Reading raw binary data from the network RTC data. Makes no attempt to parse data.
  * `Network RTC Get`       - Reading useful data from the network RTC data
  * `Network RTC Set`       - Writing data to the network RTC data
  * `Simulations Run`       - Creating and Running simulations
  * `Simulations Data Get`  - Obtaining simulation data
  * `System Automation`     - Misc system tasks
  * `Developer Tools`       - Tools that can help you make / learn how to make Ruby scripts.

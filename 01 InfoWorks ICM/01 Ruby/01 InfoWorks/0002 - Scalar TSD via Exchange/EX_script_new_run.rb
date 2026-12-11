# Scalar TSD via Exchange: create a new run that uses a scalar TSD, and optionally simulate it.
#
# A new run reads the latest TSD version when it is first simulated, so run this after loading
# data with EX_script.rb to use that data.
#
# Run from ICMExchange only (not the InfoWorks ICM UI). This script does not use WSOpenTSD.
# Validated on ICM 2027.2 Exchange.
#
# Edit the constants below before running.

require 'date'

# --- Configuration ----------------------------------------------------------

DATABASE = 'C:/Data/Example.icmm'                                 # Standalone database path
RUN_GROUP_PATH = '>MASG~Example>MODG~TSDs'                        # Model group to hold the run
RUN_NAME = 'TSD run'                                              # Must be unique in the model group
NETWORK_PATH = '>MASG~Example>MODG~Networks>NNET~Example network' # Network used by the run
COMMIT_ID = nil                                                   # nil = latest commit
TSD_PATH = '>MASG~Example>MODG~TSDs>TSDB~scalar_custom_exchange'  # Scalar TSD used by the run
START_TIME = DateTime.new(2015, 10, 12, 14, 0, 0)                 # Absolute simulation start
END_TIME = DateTime.new(2015, 10, 12, 17, 0, 0)                   # Absolute simulation end
LAUNCH_SIM = false                                                # true = simulate on the local agent
WAIT_TIMEOUT_MS = 86_400_000

# --- Create the run ---------------------------------------------------------

db = WSApplication.open(DATABASE)
group = db.model_object(RUN_GROUP_PATH)
raise "Model group not found: #{RUN_GROUP_PATH}" if group.nil?

network = db.model_object(NETWORK_PATH)
raise "Network not found: #{NETWORK_PATH}" if network.nil?

tsd = db.model_object(TSD_PATH)
raise "TSD not found: #{TSD_PATH}" if tsd.nil?

params = {
  'UseLiveData' => true,  # Use TSD: the fourth new_run argument is read as TSD ids
  'Start Time' => START_TIME,
  'End Time' => END_TIME,
  'End Duration' => true  # Use End Time rather than Duration
}

# Pass the TSD id, not the TSD object: on 2027.2 the object is rejected with
# "expected Rainfall event or Flow survey".
run = group.new_run(RUN_NAME, network, COMMIT_ID, tsd.id, nil, params)
puts "Created run: #{run.path}"

sims = []
run.children.each { |c| sims << c if c.type == 'Sim' } # WSModelObjectCollection has no select
puts "Simulations: #{sims.map(&:name).join(', ')}"

# --- Optionally launch the simulation ---------------------------------------

if LAUNCH_SIM
  WSApplication.connect_local_agent(1)
  handles = WSApplication.launch_sims(sims, '.', false, 0, 0)
  WSApplication.wait_for_jobs(handles, true, WAIT_TIMEOUT_MS)
  sims.each { |sim| puts "Sim #{sim.name} status=#{sim.status}" }
  puts 'Check the simulation log for the TSD name and version used.'
end

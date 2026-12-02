# Ecosim

Ecosim is a website that provides economic simulators for high school teachers and students. It's a work in progress.

## TODO

### Bot system

See the moduledocs of `Ecosim.Bot` and `Ecosim.BotServer` for the design.

- [ ] Simulation protocol
    - [x] Replace `bot_update/2` with a pure `bot_action(sim_state, bot_name) :: {:ok, command, params} | :skip | :stop`
    - [x] Return `:skip` when the simulation is not in a step where bots play (e.g. Market outside `:sim`)
    - [ ] Implement `bot_action/2` for the Market (offer, accept, ...) and unit-test it
    - [ ] Return `:stop` only for states that cannot be undone (e.g. the bot is no longer a participant), never for steps the teacher can go back from
- [ ] SimServer / SimManager
    - [x] `SimManager.bot_action/2` returns `:skip` until the simulation is created
    - [x] `SimServer.bot_action/2` (a call): compute the action with `bot_action/2` and apply it through the same path as `update/3` (`apply_update/3`), broadcast included. Replies `:stop` or `:ok`
    - [x] Add `SimServer.whereis/1` so bots can monitor the simulation
    - [ ] Track which participants are bots (e.g. a `bots` field in `SimManager`)
    - [ ] Start the bot processes in `create_simulation/1`, under the bots `DynamicSupervisor`
    - [ ] Rename `monitor_participant_liveview` to `monitor_participant` so bots can reuse it
- [ ] Bot module (`Ecosim.Bot`)
    - [x] Keep it a pure struct: `sim_id`, `name`, `sim_ref`
    - [x] Remove the `:idle`/`:running` state: the simulation decides with `:skip`
    - [ ] Remove `Bot.update/1`, now unused
- [ ] Bot server (`Ecosim.BotServer`)
    - [ ] Add a `DynamicSupervisor` for bots in `Ecosim.Application`
    - [ ] Start each bot under it with `restart: :temporary` (today: `GenServer.start/2`)
    - [x] `handle_continue/2`: look up the SimServer pid, monitor it, subscribe, schedule the first tick. Stop if the simulation is already gone
    - [x] `handle_info(:tick, ...)`: call `SimServer.bot_action/2`, then schedule the next tick in 1 to 3 random seconds. Stop on `:stop`
    - [x] `handle_info({:DOWN, ...})`: stop when the SimServer stops
    - [x] `handle_info(:simulation_finished, ...)`: stop when the simulation LiveView stops
    - [x] Catch-all `handle_info/2` to ignore the simulation broadcasts
    - [ ] Tests (`start_supervised!/1`): ignores broadcasts, stops on SimServer down, stops when no simulation, stops on `:stop`
- [ ] Create page
    - [ ] The "create bots" button adds bot names (e.g. "Bot 1") to `@participants`, so they go through the uniqueness check and survive `set_participants/2`
    - [ ] Tell the SimServer which participants are bots

- [ ] Add a pause button that send a pause to everybody
    - [ ] Will change the state of the sim to ignore all update
    - [ ] Will disable buttons action on liveviews
    - [ ] Bots pause by themselves: `bot_action/2` returns `:skip` while the simulation is paused

### Join Code handling
- [ ] Monitor simulation in a Genserver that monitor simulations.
- [ ] Keep the code in the Genserver.
- [ ] When a simulation ends, destroy the code and the simulation from the registry.

## Roadmap

1. Create the mode Multi
2. Create the mode One user with bots
3. Improve market simulator with tax
4. Improve market simulator with monopole
5. Add simulator bank and monetary creation, credits make deposits
6. Add simulator on inflation

## Sim ideas

- Create offer and demand graph
- Run my company to understand budget ...

## Author

Emmanuel Guefif

## Sim and abstraction

The SimulationServer will provide the following function

- new: takes a simulation type and register the caller process to the consumer list of Pub/Sub
- join: add a user and register the caller pid to an event consummer list for Pub/Sub
- update_sim: call the Simulation.update function
- info: call the Simulation.info function


### Simulation module

Each module will provides the following function
- new: takes a simulation type
- update: include undo last action for some simulation, change step too
- info: returns different entry depending on the step
    - if preparation step: returns preparation data like market model
    - if simulation step: returns info to show simulation state
    - if results step: returns results data

### Pub/Sub mechanism

Each process, the simulation_liveview and user_liveview can update the simulator. Any time the Server receives update, at the end of the modification, it triggers a broadcast to all process to tell them the state has been updated.
Upon receiving this message, all liveview process send a message via the info function and get the new state to display to the user.


### Links between process

A new simulation will create a new SimulationServer registered to the SimulationRegistry.
A user can join the simulation by retrieving the SimulationServer process and use its interface to join.

If the simulation stops, it will stop the SimulationServer. The SimulationRegistry will removes the key.

How to tell a user that the simulation has stop ? We can monitor the liveview in the SimulationServer and have a function that broadcast the end of the simulation. A user can show a page saying that the simulation has stoped.


### What happens

When creating a new simulation:
1. new live_view
2. This live_view start_link a SimulationServer
3. The simulation server create an random id and register itself to the simulation_registry and keep the caller process id as an event consumer
4. Returns the GenServer pid()
5. It uses the server client interface to send message



When joining a new simulation:
1. In the joining liveview: user type the joining code, a name and click join
2. Check the registry and get the type, build the url and redirect user to the user_live.ex
3. The user_live.ex get the server, register the new user and subscribe to the GenServer event.
4. Each time we receive handle_info("sim-update"), we refresh state using info()


## PubSub

We won't use the pub sub system. We will register the sim_liveview and user_liveview processes in the GenServer.
Anytime an update is trigger, it send a message to all liveviews. On receiving this message, liveviews will use the `info` function to send a message to the simulator and retrieve the new state.

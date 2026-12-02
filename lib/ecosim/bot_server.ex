defmodule Ecosim.BotServer do
  @moduledoc """
  A GenServer that runs one bot (`Ecosim.Bot`) in a simulation.

  There is one `BotServer` per bot. It only handles timing: what the bot does
  is decided by the simulation, through
  `Ecosim.Sim.SimulationProtocol.bot_action/2`. See `Ecosim.Bot` for the
  overall design.

  ## Lifecycle

    1. *(Planned)* Bot names are added to the participants on the create page, like any
       other participant, so they go through the uniqueness check. The
       SimServer keeps track of which participants are bots.
    2. *(Planned)* When the simulation is created (`Ecosim.Sim.SimServer.create_simulation/1`),
       the SimServer starts one `BotServer` per bot under a bots
       `DynamicSupervisor`, with `restart: :temporary`: a crashed bot is not
       restarted.
    3. In `handle_continue/2`, the bot finds the SimServer pid with
       `Ecosim.Sim.SimServer.whereis/1`, monitors it, subscribes to the
       simulation and schedules its first tick. If the simulation is already
       gone, the bot stops.
    4. On every `:tick`, it calls `Ecosim.Sim.SimServer.bot_action/2`, then
       schedules the next tick in 1 to 3 random seconds with
       `Process.send_after/3`. It never calls itself with `GenServer.call/2`,
       which would deadlock.
    5. The bot stops when:
         * `bot_action/2` replies `:stop`: the simulation says it has
           nothing left to do;
         * it receives `:simulation_finished`: the simulation LiveView stopped;
         * it receives `:DOWN` from the SimServer: the simulation stopped for
           any other reason (orphan timeout, crash, ...).

  The bot monitors the SimServer rather than linking to it, so a crashing bot
  never takes the simulation down. If the SimServer should remove a bot that
  stopped from the participants, it can monitor the bot like it monitors a
  participant's LiveView.

  ## Messages

    * `:tick` - play once and schedule the next tick, or stop on `:stop`.
    * `:simulation_finished` - stop.
    * `{:DOWN, ref, :process, pid, reason}` from the SimServer - stop.
    * Anything else, such as the simulation broadcasts (`:update`,
      `:new_participants`, ...) - ignored by a catch-all clause. The bot does
      not need them: the simulation decides for it in `bot_action/2`.

  > #### Work in progress {: .warning}
  >
  > Bots are started with `start/2` (`GenServer.start/2`), not yet by the
  > SimServer under a `DynamicSupervisor`. See the README TODO list.
  """

  use GenServer

  alias Ecosim.Sim.SimServer
  alias Ecosim.Bot

  # Client ************************************************************

  def start(sim_id, bot_name) do
    case GenServer.start(__MODULE__, {sim_id, bot_name}) do
      {:ok, pid} -> {:ok, pid}
      error -> error
    end
  end

  # Server ************************************************************

  @impl true
  def init({sim_id, bot_name}) do
    {:ok, Ecosim.Bot.new(sim_id, bot_name), {:continue, :step}}
  end

  @impl true
  def handle_continue(:step, %Bot{} = state) do
    case SimServer.whereis(state.sim_id) do
      # The simulation is already gone: nothing to play.
      nil ->
        {:stop, {:shutdown, :no_simulation}, state}

      pid ->
        ref = Process.monitor(pid)
        SimServer.subscribe(state.sim_id)
        send_tick()
        {:noreply, %Bot{state | sim_ref: ref}}
    end
  end

  # Schedule the next tick in 1 to 3 seconds.
  defp send_tick() do
    Process.send_after(self(), :tick, Enum.random(1_000..3_000))
  end

  # handle_info

  @impl true
  def handle_info({:DOWN, ref, :process, _, _}, %Bot{sim_ref: ref} = state) do
    {:stop, {:shutdown, :simulation_genserver_stopped}, state}
  end

  @impl true
  def handle_info(:simulation_finished, state) do
    {:stop, {:shutdown, :simulation_genserver_stopped}, state}
  end

  @impl true
  def handle_info(:tick, state) do
    case SimServer.bot_action(state.sim_id, state.name) do
      :ok ->
        send_tick()
        {:noreply, state}

      :stop ->
        {:stop, {:shutdown, :bot_finished}, state}
    end
  end

  # Catch-all: ignore the other simulation broadcasts (:update,
  # :new_participants, ...). The bot gets what it needs through bot_action/2.
  def handle_info(_msg, state), do: {:noreply, state}
end

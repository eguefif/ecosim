defmodule Ecosim.Bot do
  @moduledoc """
  The state of one bot: a pure struct, run by an `Ecosim.BotServer` process.

  A bot is a participant of a simulation that no human controls. It has a name
  in the simulation's participant list, like any other participant, and it
  changes the simulation only through the `Ecosim.Sim.SimServer` API.

  ## Who does what

    * `Ecosim.Bot` (this module) holds the data a bot needs: the `sim_id` of
      its simulation, its `name` and `sim_ref`, the monitor reference of the
      SimServer. It has no logic about the simulation itself.
    * `Ecosim.BotServer` is the process. It only handles timing: on every tick
      it asks the simulation to play for the bot.
    * The simulation decides what the bot does. Each simulation implements
      `Ecosim.Sim.SimulationProtocol.bot_action/2`, a pure function that takes
      the simulation state and the bot name and returns
      `{:ok, command, params}`, `:skip` or `:stop`.
    * `Ecosim.Sim.SimServer.bot_action/2` computes the action with
      `bot_action/2` and applies it through the same path as
      `Ecosim.Sim.SimServer.update/3`. The bot's move is validated and
      broadcast like a human participant's, in one atomic step. It replies
      `:stop` when the bot has nothing left to do, `:ok` otherwise.

  ## No running state

  A bot does not track whether the simulation started, stopped or is paused.
  It ticks all the time, and `bot_action/2` returns `:skip` when the simulation
  is in a step where bots do not play (e.g. a Market outside its `:sim` step),
  or when it is paused.

  > #### Work in progress {: .warning}
  >
  > `update/1` below comes from the first version of the wiring and is no
  > longer used: `Ecosim.BotServer` calls `SimServer.bot_action/2` directly.
  > See the README TODO list.
  """

  defstruct sim_id: nil, name: nil, sim_ref: nil

  @type t() :: %{
          sim_id: non_neg_integer() | nil,
          name: String.t() | nil,
          sim_ref: reference() | nil
        }

  def new(sim_id, bot_name) do
    %__MODULE__{
      sim_id: sim_id,
      name: bot_name
    }
  end

  def update(bot) do
    Ecosim.Sim.SimServer.bot_action(bot.sim_id, bot.name)
    bot
  end
end

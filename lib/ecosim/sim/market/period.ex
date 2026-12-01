defmodule Ecosim.Sim.Market.Period do
  @moduledoc """
  A period gathers several actions. It's part of a Market simulation.
  Think of a period as a day.
  There is a list of actors. Each time a transaction is made by two actors, they
  are removed from the period's actor list.
  """
  alias Ecosim.Sim.Market.Action
  alias Ecosim.Sim.Market.Actor

  defstruct [:actors, actions: []]

  @type t() :: %__MODULE__{
          actions: [Action.t()],
          actors: [Actor.t()]
        }

  @typedoc "An actor's current offer."
  @type offer() :: %{name: String.t(), price: number()}

  @typedoc "A transaction, as returned by `Ecosim.Sim.Market.Action.transaction/1`."
  @type transaction() :: %{buyer: String.t(), seller: String.t(), price: number()}

  @type period_info() :: %{
          sellers: [offer()],
          buyers: [offer()],
          active_actors: [Actor.t()],
          transactions: [transaction()]
        }

  @doc """
  Create a period with no actions and `actors` as active actors.
  """
  @spec new([Actor.t()]) :: t()
  def new(actors) do
    %__MODULE__{actions: [], actors: actors}
  end

  @doc """
  Return information regarding the period:

  - `sellers`: the current offer of each active seller since the last
    transaction, cheapest first.
  - `buyers`: the current offer of each active buyer since the last
    transaction, highest first.
  - `active_actors`: the actors who have not made a transaction yet.
  - `transactions`: every transaction of the period, in order.
  """
  @spec info(t()) :: period_info()
  def info(%__MODULE__{} = period) do
    %{
      sellers: sellers_prices(period),
      buyers: buyers_prices(period),
      active_actors: period.actors,
      transactions: transactions(period)
    }
  end

  @doc """
  Return the transactions of the period, in order.
  """
  @spec transactions(t()) :: [transaction()]
  def transactions(%__MODULE__{} = period) do
    period.actions
    |> Enum.filter(&Action.is_transaction/1)
    |> Enum.map(&Action.transaction(&1))
  end

  @spec buyers_prices(t()) :: [offer()]
  defp buyers_prices(%__MODULE__{} = period) do
    period
    |> ordered_prices_since_transaction(&>/2)
    |> Enum.filter(&(&1.action == :buy_at))
    |> Enum.map(fn action ->
      %{name: action.params.actor.name, price: action.params.price}
    end)
  end

  @spec sellers_prices(t()) :: [offer()]
  defp sellers_prices(%__MODULE__{} = period) do
    period
    |> ordered_prices_since_transaction(&</2)
    |> Enum.filter(&(&1.action == :sell_at))
    |> Enum.map(fn action ->
      %{name: action.params.actor.name, price: action.params.price}
    end)
  end

  # The latest offer of each active actor since the last transaction, sorted
  # by price with `comparison_function`.
  @spec ordered_prices_since_transaction(t(), (number(), number() -> boolean())) ::
          [Action.t()]
  defp ordered_prices_since_transaction(%__MODULE__{} = period, comparison_function) do
    period.actions
    |> Enum.reverse()
    |> Enum.take_while(&(not Action.is_transaction(&1)))
    |> Enum.uniq_by(&(Action.get_actor(&1) |> Map.get(:name)))
    |> Enum.filter(&(Action.get_actor(&1) in period.actors))
    |> Enum.sort(fn action1, action2 ->
      comparison_function.(Action.price(action1), Action.price(action2))
    end)
  end

  @doc """
  Remove the last action of the period. If it was a transaction, both actors
  get back to the active actors. Does nothing on a period without actions.
  """
  @spec remove_last_action(t()) :: t()
  def remove_last_action(%__MODULE__{} = period) when length(period.actions) == 0, do: period

  def remove_last_action(%__MODULE__{} = period) when length(period.actions) != 0 do
    {action, rest} = List.pop_at(period.actions, -1)

    actors =
      if action.action == :transact do
        %{actors: actors} = action.params
        [actor1, actor2] = actors
        period.actors |> List.insert_at(-1, actor1) |> List.insert_at(-1, actor2)
      else
        period.actors
      end

    %__MODULE__{
      actions: rest,
      actors: actors
    }
  end

  @doc """
  Add an action to the list of actions when actors are in the list.
  If actors are not in the list, it returns the period as it was.

  An action can be:
  - `:buy_at`, with `t:Ecosim.Sim.Market.Action.offer_params/0`
  - `:sell_at`, with `t:Ecosim.Sim.Market.Action.offer_params/0`
  - `:accept`, with `t:Ecosim.Sim.Market.Action.accept_params/0`

  Note that an `:accept` creates a `:transact` action and removes both actors
  from the active actors.
  """
  @spec add_action(t(), :accept, Action.accept_params()) :: t()
  @spec add_action(t(), :buy_at | :sell_at, Action.offer_params()) :: t()
  def add_action(%__MODULE__{} = period, :accept, %{actors: [actor1, actor2]} = params) do
    if actor1 in period.actors && actor2 in period.actors do
      action = Action.new(:accept, params)
      actors_to_remove = [actor1.name, actor2.name]

      %__MODULE__{
        actors: Enum.reject(period.actors, fn actor -> actor.name in actors_to_remove end),
        actions: List.insert_at(period.actions, -1, action)
      }
    else
      period
    end
  end

  def add_action(%__MODULE__{} = period, action, %{actor: actor} = params) do
    if actor in period.actors do
      action = Action.new(action, params)

      %__MODULE__{
        period
        | actions: List.insert_at(period.actions, -1, action)
      }
    else
      period
    end
  end

  @doc """
  Return the period's actions, oldest first.
  """
  @spec actions(t()) :: [Action.t()]
  def actions(%__MODULE__{} = period) do
    period.actions
  end

  @doc """
  Return the most recent offer made since the last transaction by one of
  `actors` that is still active, or `:none`.
  """
  @spec get_last_offer_from(t(), [Actor.t()]) :: Action.t() | :none
  def get_last_offer_from(%__MODULE__{} = period, actors) do
    actor_list = period.actors |> Enum.filter(&(&1 in actors))

    period.actions
    |> Enum.reverse()
    |> Enum.take_while(&(&1.action != :transact))
    |> Enum.find(:none, &actor_in_list?(&1, actor_list))
  end

  @spec actor_in_list?(Action.t(), [Actor.t()]) :: boolean()
  defp actor_in_list?(action, actor_list) when action.action != :transact do
    actor = Action.get_actor(action)
    actor in actor_list
  end
end

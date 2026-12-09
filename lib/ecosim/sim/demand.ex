defmodule Ecosim.Sim.Demand do
  @moduledoc """
  The Demand simulation: build demand curves from the participants' willingness
  to pay.

  In the `:preparation` step, the teacher defines a list of items. In the
  `:sim` step, the items are shown one at a time: each participant gives the
  maximum price they are willing to pay for the current item (their bid), and
  the teacher moves to the next item when enough bids are in. In the `:result`
  step, the bids of each item are turned into a demand curve.

  Each participant has a budget: the sum of their bids on every item cannot
  exceed it. The teacher sets a default budget for everyone and can change it
  for some participants, by name, in the `:preparation` step. A participant
  who joins later gets the default budget. The items and budgets together are
  the simulation's setup, which can be saved and loaded again (see
  `Ecosim.Sim.Demand.SetupFile`).

  The participants are not stored here: they belong to `Ecosim.Sim.SimManager`,
  which adds them to the info as `participants` (see
  `Ecosim.Sim.SimManager.info/1`). Use `current_bids_count/1` on that info to
  count the bids of the participants still in the simulation, and
  `budget/2` and `available_budget/2` for a participant's budget.

  It is driven through `Ecosim.Sim.SimulationProtocol`.
  """

  @default_budget 100

  defstruct items: [],
            bids: %{},
            current_item_index: 0,
            step: :preparation,
            next_item_id: 1,
            default_budget: @default_budget,
            budgets: %{}

  @typedoc "An item participants bid on."
  @type item() :: %{id: pos_integer(), name: String.t()}

  @type price() :: number()

  @typedoc "Bids per item id, then per participant name."
  @type bids() :: %{pos_integer() => %{String.t() => price()}}

  @type step() :: :preparation | :sim | :result

  @typedoc "Budgets that differ from the default one, by participant name."
  @type budgets() :: %{String.t() => price()}

  @type t() :: %__MODULE__{
          items: [item()],
          bids: bids(),
          current_item_index: non_neg_integer(),
          step: step(),
          next_item_id: pos_integer(),
          default_budget: price(),
          budgets: budgets()
        }

  @typedoc "What a setup holds: the item names, in order, and the budgets."
  @type setup() :: %{items: [String.t()], default_budget: price(), budgets: budgets()}

  @typedoc "Commands accepted by `Ecosim.Sim.SimulationProtocol.update/3`."
  @type command() ::
          :add_item
          | :remove_item
          | :step_forward
          | :step_back
          | :next_item
          | :previous_item
          | :bid
          | :restart_sim
          | :set_default_budget
          | :set_budget
          | :load_setup

  @typedoc "A point of a plot."
  @type point() :: %{x: number(), y: number()}

  @typedoc """
  One line of a demand schedule: at `price`, `quantity` participants are
  willing to buy.
  """
  @type schedule_line() :: %{price: price(), quantity: pos_integer()}

  @type item_result() :: %{
          id: pos_integer(),
          name: String.t(),
          bids: %{String.t() => price()},
          schedule: [schedule_line()],
          curve: [point()],
          line: [point()],
          stats: %{count: non_neg_integer(), min: price(), max: price(), mean: float()} | nil
        }

  @typedoc "Budget info, in every step. `spent` is the sum of each participant's bids."
  @type budget_info() :: %{
          default_budget: price(),
          budgets: budgets(),
          spent: %{String.t() => price()}
        }

  @type preparation_info() :: %{step: :preparation, items: [item()]}

  @type sim_info() :: %{
          step: :sim,
          items: [item()],
          current_item: item(),
          current_item_index: non_neg_integer(),
          items_count: pos_integer(),
          current_bids: %{String.t() => price()}
        }

  @type result_info() :: %{step: :result, items: [item_result()]}

  @doc """
  Create a new Demand simulation, in `:preparation` and without items.
  """
  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc "The default budget of a new simulation."
  @spec default_budget() :: price()
  def default_budget, do: @default_budget

  @doc """
  Return the budget of participant `name` from a simulation info: their own
  budget if the teacher set one, the default budget otherwise.
  """
  @spec budget(budget_info() | t(), String.t()) :: price()
  def budget(%{budgets: budgets, default_budget: default}, name),
    do: Map.get(budgets, name, default)

  @doc """
  Return what participant `name` has left from a `:sim` or `:result` info:
  their budget minus all their bids, the current item's included.
  """
  @spec remaining_budget(map(), String.t()) :: price()
  def remaining_budget(%{spent: spent} = info, name) do
    budget(info, name) - Map.get(spent, name, 0)
  end

  @doc """
  Return how much participant `name` can bid on the current item, from a
  `:sim` info: their budget minus their bids on the other items. Their bid on
  the current item is not counted, since a new bid replaces it.
  """
  @spec available_budget(map(), String.t()) :: price()
  def available_budget(%{spent: spent, current_bids: current_bids} = info, name) do
    budget(info, name) - Map.get(spent, name, 0) + Map.get(current_bids, name, 0)
  end

  @doc """
  Return the setup of a simulation info: the item names and the budgets.
  """
  @spec setup(map()) :: setup()
  def setup(%{items: items, default_budget: default_budget, budgets: budgets}) do
    %{items: Enum.map(items, & &1.name), default_budget: default_budget, budgets: budgets}
  end

  @doc """
  Return the number of participants of `info` that have bid on the current
  item.

  `info` is a `:sim` info with the `participants` added by
  `Ecosim.Sim.SimManager.info/1`. A participant who left the simulation after
  bidding is not counted, so the count never exceeds the number of
  participants. Their bid is still used in the results.
  """
  @spec current_bids_count(map()) :: non_neg_integer()
  def current_bids_count(%{current_bids: bids, participants: participants}) do
    Enum.count(participants, &Map.has_key?(bids, &1))
  end

  @doc """
  Return the demand schedule of `prices`: one line per distinct price, highest
  first, with the number of prices greater than or equal to it.

      iex> Ecosim.Sim.Demand.schedule([5, 10, 5, 2])
      [%{price: 10, quantity: 1}, %{price: 5, quantity: 3}, %{price: 2, quantity: 4}]
  """
  @spec schedule([price()]) :: [schedule_line()]
  def schedule(prices) do
    prices
    |> Enum.frequencies()
    |> Enum.sort_by(fn {price, _count} -> price end, :desc)
    |> Enum.map_reduce(0, fn {price, count}, quantity ->
      {%{price: price, quantity: quantity + count}, quantity + count}
    end)
    |> elem(0)
  end

  @doc """
  Return the points of the demand curve of `prices`, with the quantity on x
  and the price on y. Plot it as a step line where each step starts at its
  point (Chart.js `stepped: "before"`).

  The curve starts at quantity 0 on the highest price. It is empty without
  prices.

      iex> Ecosim.Sim.Demand.curve([5, 10, 5])
      [%{x: 0, y: 10}, %{x: 1, y: 10}, %{x: 3, y: 5}]
  """
  @spec curve([price()]) :: [point()]
  def curve([]), do: []

  def curve(prices) do
    case line(prices) do
      [] -> []
      [first | _] = points -> [%{first | x: 0} | points]
    end
  end

  @doc """
  Return the points of the continuous demand curve of `prices`: one point per
  line of the demand schedule, with the quantity on x and the price on y, to
  plot as straight segments.

      iex> Ecosim.Sim.Demand.line([5, 10, 5])
      [%{x: 1, y: 10}, %{x: 3, y: 5}]
  """
  @spec line([price()]) :: [point()]
  def line(prices) do
    prices |> schedule() |> Enum.map(&%{x: &1.quantity, y: &1.price})
  end

  defimpl Ecosim.Sim.SimulationProtocol do
    alias Ecosim.Sim.Demand

    @doc """
    Update the simulation according to `command` (see
    `t:Ecosim.Sim.Demand.command/0`) and its `params`:

    - `:add_item`: params `%{name: name}`. Only in `:preparation`.
    - `:remove_item`: params `%{item_id: id}`. Only in `:preparation`.
    - `:step_forward`, `:step_back`: move between the `:preparation`, `:sim`
      and `:result` steps. Nothing happens past the first or last step. Going
      from `:preparation` to `:sim` needs at least one item and starts at the
      first item.
    - `:next_item`, `:previous_item`: change the current item. Only in `:sim`.
      Nothing happens past the first or last item.
    - `:bid`: params `%{participant: name, price: price}`, with an optional
      `item_id`. Set the participant's bid on the current item, replacing the
      previous one. Only in `:sim`. When `item_id` is given and is no longer
      the current item (the teacher moved on), the bid is rejected.
      The sum of the participant's bids on every item must stay within their
      budget.
    - `:restart_sim`: remove every bid and go back to the first item of the
      `:sim` step. The items and budgets are kept.
    - `:set_default_budget`: params `%{budget: budget}`. Only in
      `:preparation`.
    - `:set_budget`: params `%{participant: name, budget: budget}`. Give a
      participant their own budget, or the default one again with `budget:
      nil`. Only in `:preparation`.
    - `:load_setup`: params `t:Ecosim.Sim.Demand.setup/0`. Replace the items
      and budgets, and remove every bid. Only in `:preparation`.

    ### Errors
    - `:not_in_preparation`, `:not_in_sim`: the command is not allowed in the
      current step.
    - `:empty_name`, `:duplicate_item`: invalid `:add_item` name.
    - `:no_items`: `:step_forward` or `:restart_sim` without items.
    - `:invalid_price`: the price is not a number greater than or equal to 0.
    - `:item_changed`: the bid's `item_id` is not the current item.
    - `:over_budget`: the bid would take the participant over their budget.
    - `:invalid_budget`: the budget is not a number greater than or equal to 0.
    """
    @spec update(Demand.t(), Demand.command(), map()) :: {:ok, Demand.t()} | {:error, atom()}
    def update(%Demand{step: :preparation} = sim, :add_item, %{name: name})
        when is_binary(name) do
      name = String.trim(name)

      cond do
        name == "" ->
          {:error, :empty_name}

        Enum.any?(sim.items, &(String.downcase(&1.name) == String.downcase(name))) ->
          {:error, :duplicate_item}

        true ->
          item = %{id: sim.next_item_id, name: name}
          {:ok, %Demand{sim | items: sim.items ++ [item], next_item_id: sim.next_item_id + 1}}
      end
    end

    def update(%Demand{step: :preparation} = sim, :remove_item, %{item_id: id}) do
      {:ok,
       %Demand{
         sim
         | items: Enum.reject(sim.items, &(&1.id == id)),
           bids: Map.delete(sim.bids, id)
       }}
    end

    def update(%Demand{step: :preparation} = sim, :set_default_budget, %{budget: budget}) do
      if valid_budget?(budget),
        do: {:ok, %Demand{sim | default_budget: budget}},
        else: {:error, :invalid_budget}
    end

    def update(%Demand{step: :preparation} = sim, :set_budget, %{participant: name, budget: nil}),
      do: {:ok, %Demand{sim | budgets: Map.delete(sim.budgets, name)}}

    def update(%Demand{step: :preparation} = sim, :set_budget, %{
          participant: name,
          budget: budget
        })
        when is_binary(name) do
      if valid_budget?(budget),
        do: {:ok, %Demand{sim | budgets: Map.put(sim.budgets, name, budget)}},
        else: {:error, :invalid_budget}
    end

    def update(
          %Demand{step: :preparation},
          :load_setup,
          %{items: names, default_budget: default_budget, budgets: budgets}
        )
        when is_list(names) and is_map(budgets) do
      if valid_budget?(default_budget) and Enum.all?(Map.values(budgets), &valid_budget?/1) do
        Enum.reduce_while(
          names,
          {:ok, %Demand{default_budget: default_budget, budgets: budgets}},
          fn
            name, {:ok, sim} ->
              case update(sim, :add_item, %{name: name}) do
                {:ok, sim} -> {:cont, {:ok, sim}}
                error -> {:halt, error}
              end
          end
        )
      else
        {:error, :invalid_budget}
      end
    end

    def update(%Demand{}, command, _params)
        when command in [:add_item, :remove_item, :set_default_budget, :set_budget, :load_setup],
        do: {:error, :not_in_preparation}

    def update(%Demand{step: :preparation, items: []}, :step_forward, _params),
      do: {:error, :no_items}

    def update(%Demand{step: :preparation} = sim, :step_forward, _params),
      do: {:ok, %Demand{sim | step: :sim, current_item_index: 0}}

    def update(%Demand{step: :sim} = sim, :step_forward, _params),
      do: {:ok, %Demand{sim | step: :result}}

    def update(%Demand{step: :result} = sim, :step_forward, _params), do: {:ok, sim}

    def update(%Demand{step: :preparation} = sim, :step_back, _params), do: {:ok, sim}

    def update(%Demand{step: :sim} = sim, :step_back, _params),
      do: {:ok, %Demand{sim | step: :preparation}}

    def update(%Demand{step: :result} = sim, :step_back, _params),
      do: {:ok, %Demand{sim | step: :sim}}

    def update(%Demand{step: :sim} = sim, :next_item, _params) do
      index = min(sim.current_item_index + 1, length(sim.items) - 1)
      {:ok, %Demand{sim | current_item_index: index}}
    end

    def update(%Demand{step: :sim} = sim, :previous_item, _params) do
      {:ok, %Demand{sim | current_item_index: max(sim.current_item_index - 1, 0)}}
    end

    def update(%Demand{step: :sim} = sim, :bid, %{participant: name, price: price} = params)
        when is_binary(name) and is_number(price) and price >= 0 do
      %{id: item_id} = current_item(sim)

      cond do
        Map.get(params, :item_id, item_id) != item_id ->
          {:error, :item_changed}

        price > available_budget(sim, name) ->
          {:error, :over_budget}

        true ->
          bids = Map.update(sim.bids, item_id, %{name => price}, &Map.put(&1, name, price))
          {:ok, %Demand{sim | bids: bids}}
      end
    end

    def update(%Demand{step: :sim}, :bid, _params), do: {:error, :invalid_price}

    def update(%Demand{}, command, _params) when command in [:next_item, :previous_item, :bid],
      do: {:error, :not_in_sim}

    def update(%Demand{items: []}, :restart_sim, _params), do: {:error, :no_items}

    def update(%Demand{} = sim, :restart_sim, _params),
      do: {:ok, %Demand{sim | bids: %{}, current_item_index: 0, step: :sim}}

    @doc """
    Return information on the simulation, adapted to its step:

    Every step also has the budgets (`t:Ecosim.Sim.Demand.budget_info/0`).

    - `:preparation`: the items.
    - `:sim`: the items, the current item with its position, and the bids on
      the current item (`current_bids`, by participant name).
    - `:result`: for each item, its bids, demand schedule, demand curve as
      steps (`curve`) and as a continuous line (`line`), and
      statistics (`nil` without bids).
    """
    @spec info(Demand.t()) :: Demand.preparation_info() | Demand.sim_info() | Demand.result_info()
    def info(%Demand{} = sim), do: sim |> step_info() |> Map.merge(budget_info(sim))

    defp step_info(%Demand{step: :preparation} = sim) do
      %{step: :preparation, items: sim.items}
    end

    defp step_info(%Demand{step: :sim} = sim) do
      item = current_item(sim)

      %{
        step: :sim,
        items: sim.items,
        current_item: item,
        current_item_index: sim.current_item_index,
        items_count: length(sim.items),
        current_bids: Map.get(sim.bids, item.id, %{})
      }
    end

    defp step_info(%Demand{step: :result} = sim) do
      %{step: :result, items: Enum.map(sim.items, &item_result(sim, &1))}
    end

    defp budget_info(%Demand{} = sim) do
      %{default_budget: sim.default_budget, budgets: sim.budgets, spent: spent(sim)}
    end

    # The sum of each participant's bids on every item.
    defp spent(%Demand{} = sim) do
      sim.bids
      |> Map.values()
      |> Enum.flat_map(&Map.to_list/1)
      |> Enum.reduce(%{}, fn {name, price}, spent ->
        Map.update(spent, name, price, &(&1 + price))
      end)
    end

    # What `name` can bid on the current item: their budget minus their bids
    # on the other items.
    defp available_budget(%Demand{} = sim, name) do
      %{id: item_id} = current_item(sim)

      spent_elsewhere =
        sim.bids
        |> Enum.reject(fn {id, _bids} -> id == item_id end)
        |> Enum.map(fn {_id, bids} -> Map.get(bids, name, 0) end)
        |> Enum.sum()

      Demand.budget(sim, name) - spent_elsewhere
    end

    defp valid_budget?(budget), do: is_number(budget) and budget >= 0

    @spec current_item(Demand.t()) :: Demand.item()
    defp current_item(%Demand{} = sim), do: Enum.at(sim.items, sim.current_item_index)

    @spec item_result(Demand.t(), Demand.item()) :: Demand.item_result()
    defp item_result(%Demand{} = sim, item) do
      bids = Map.get(sim.bids, item.id, %{})
      prices = Map.values(bids)

      Map.merge(item, %{
        bids: bids,
        schedule: Demand.schedule(prices),
        curve: Demand.curve(prices),
        line: Demand.line(prices),
        stats: stats(prices)
      })
    end

    defp stats([]), do: nil

    defp stats(prices) do
      %{
        count: length(prices),
        min: Enum.min(prices),
        max: Enum.max(prices),
        mean: Enum.sum(prices) / length(prices)
      }
    end

    @doc """
    In the `:sim` step, a bot that has not bid on the current item bids a
    random price between 1 and 20, within what is left of its budget.
    Otherwise it skips its turn.
    """
    @spec bot_action(Demand.t(), String.t()) :: {:ok, :bid, map()} | :skip
    def bot_action(%Demand{step: :sim} = sim, bot_name) do
      %{id: item_id} = current_item(sim)

      if Map.has_key?(Map.get(sim.bids, item_id, %{}), bot_name) do
        :skip
      else
        price = min(Enum.random(1..20), max(available_budget(sim, bot_name), 0))
        {:ok, :bid, %{participant: bot_name, price: price}}
      end
    end

    def bot_action(%Demand{}, _bot_name), do: :skip
  end
end

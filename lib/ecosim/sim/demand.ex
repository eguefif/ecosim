defmodule Ecosim.Sim.Demand do
  @moduledoc """
  The Demand simulation: build demand curves from the participants' willingness
  to pay.

  In the `:preparation` step, the teacher defines a list of items. In the
  `:sim` step, the items are shown one at a time: each participant gives the
  maximum price they are willing to pay for the current item (their bid), and
  the teacher moves to the next item when enough bids are in. In the `:result`
  step, the bids of each item are turned into a demand curve.

  The participants are not stored here: they belong to `Ecosim.Sim.SimManager`,
  which adds them to the info as `participants` (see
  `Ecosim.Sim.SimManager.info/1`). Use `current_bids_count/1` on that info to
  count the bids of the participants still in the simulation.

  It is driven through `Ecosim.Sim.SimulationProtocol`.
  """

  defstruct items: [],
            bids: %{},
            current_item_index: 0,
            step: :preparation,
            next_item_id: 1

  @typedoc "An item participants bid on."
  @type item() :: %{id: pos_integer(), name: String.t()}

  @type price() :: number()

  @typedoc "Bids per item id, then per participant name."
  @type bids() :: %{pos_integer() => %{String.t() => price()}}

  @type step() :: :preparation | :sim | :result

  @type t() :: %__MODULE__{
          items: [item()],
          bids: bids(),
          current_item_index: non_neg_integer(),
          step: step(),
          next_item_id: pos_integer()
        }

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
    - `:restart_sim`: remove every bid and go back to the first item of the
      `:sim` step. The items are kept.

    ### Errors
    - `:not_in_preparation`, `:not_in_sim`: the command is not allowed in the
      current step.
    - `:empty_name`, `:duplicate_item`: invalid `:add_item` name.
    - `:no_items`: `:step_forward` or `:restart_sim` without items.
    - `:invalid_price`: the price is not a number greater than or equal to 0.
    - `:item_changed`: the bid's `item_id` is not the current item.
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

    def update(%Demand{}, command, _params) when command in [:add_item, :remove_item],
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

      if Map.get(params, :item_id, item_id) == item_id do
        bids = Map.update(sim.bids, item_id, %{name => price}, &Map.put(&1, name, price))
        {:ok, %Demand{sim | bids: bids}}
      else
        {:error, :item_changed}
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

    - `:preparation`: the items.
    - `:sim`: the items, the current item with its position, and the bids on
      the current item (`current_bids`, by participant name).
    - `:result`: for each item, its bids, demand schedule, demand curve as
      steps (`curve`) and as a continuous line (`line`), and
      statistics (`nil` without bids).
    """
    @spec info(Demand.t()) :: Demand.preparation_info() | Demand.sim_info() | Demand.result_info()
    def info(%Demand{step: :preparation} = sim) do
      %{step: :preparation, items: sim.items}
    end

    def info(%Demand{step: :sim} = sim) do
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

    def info(%Demand{step: :result} = sim) do
      %{step: :result, items: Enum.map(sim.items, &item_result(sim, &1))}
    end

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
    random price between 1 and 20. Otherwise it skips its turn.
    """
    @spec bot_action(Demand.t(), String.t()) :: {:ok, :bid, map()} | :skip
    def bot_action(%Demand{step: :sim} = sim, bot_name) do
      %{id: item_id} = current_item(sim)

      if Map.has_key?(Map.get(sim.bids, item_id, %{}), bot_name) do
        :skip
      else
        {:ok, :bid, %{participant: bot_name, price: Enum.random(1..20)}}
      end
    end

    def bot_action(%Demand{}, _bot_name), do: :skip
  end
end

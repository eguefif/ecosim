defmodule Ecosim.Sim.Market do
  @moduledoc """
  This is the Market simulation. It uses the Vernon Smith protocol
  describeb in `An Experimental Study of Competitive Market Behavior - 1962`.

  Actors are divided in buyers and sellers. They both have a willingness to do something.
  Buyers have a WTB, Willingness To Buy. It's price above which they won't buy.
  Sellers have a WTA, Willingness To Accept to sell. It's a price underneath which they won't sell.

  A simulation is divided in periods, which are composed of actions:
  - buy_at: a buyer offers to buy at a price.
  - sell_at: a seller offers to sell at a price.
  - accept: a buyer and a seller agree on a price, which records a transaction.

  An actor can do an action at any given time. When a transaction is made, both the seller and
  the buyer are removed from the period.

  A period ends when the `:add_period` command is used. Any time a new period is created,
  buyers and sellers get back to the simulation with the same WTA and WTB.

  The market goes through three steps: `:preparation` (actors are set up),
  `:sim` (actors trade) and `:result` (plots and transactions are shown).
  It is driven through `Ecosim.Sim.SimulationProtocol`.
  """
  defstruct buyers: [],
            sellers: [],
            periods: [],
            step: :preparation,
            market_model: 1,
            active_period_index: 0

  alias Ecosim.Sim.Market.Period
  alias Ecosim.Sim.Market.Action
  alias Ecosim.Sim.Market.Actor

  @type t() :: %__MODULE__{
          buyers: [Actor.t()],
          sellers: [Actor.t()],
          periods: [Period.t()],
          step: :preparation | :sim | :result,
          market_model: integer(),
          active_period_index: integer()
        }

  @typedoc "Commands accepted by `Ecosim.Sim.SimulationProtocol.update/3`."
  @type command() ::
          :add_period
          | :undo
          | :step_back
          | :step_forward
          | :set_actors
          | :restart_sim
          | :change_active_period
          | :select_model
          | :accept
          | :offer

  @type buyers() :: [Actor.t()]
  @type sellers() :: [Actor.t()]
  @type price() :: number()
  @type accept_params() :: %{seller: Actor.t(), buyer: Actor.t(), price: number()}
  @type select_model_params() :: %{market_model: integer()}
  @type transaction() :: %{buyer: String.t(), seller: String.t(), price: number()}
  @type step() :: :preparation | :sim | :result

  @typedoc "A point of a plot."
  @type point() :: %{x: number(), y: number()}

  @type preparation_info() :: %{
          actors: [Actor.t()],
          step: :preparation,
          market_model: integer()
        }

  @type sim_info() :: %{
          transactions: [transaction()],
          sellers: [%{name: String.t(), price: number()}],
          buyers: [%{name: String.t(), price: number()}],
          active_actors: [Actor.t()],
          actors: [Actor.t()],
          periods_length: pos_integer(),
          active_period_index: non_neg_integer(),
          step: :sim
        }

  @type result_info() :: %{
          step: :result,
          transactions: [{non_neg_integer(), [transaction()]}],
          market_plot: [[point()]],
          price_per_transaction_plot: [point()],
          transactions_per_period_plot: [point()]
        }

  @type change_active_period_params() :: %{
          period: integer()
        }

  @type set_actors_params() :: %{buyers: [Actor.t()], sellers: [Actor.t()]}

  @doc """
  Create a new Market with one period from a list of `buyers` and `sellers`
  whose WTs are already set.
  """
  @spec new(buyers(), sellers(), integer()) :: t()
  def new(buyers, sellers, market_model)
      when is_list(buyers) and is_list(sellers) do
    period = Period.new(buyers ++ sellers)

    %__MODULE__{
      buyers: buyers,
      sellers: sellers,
      periods: [period],
      step: :preparation,
      market_model: market_model,
      active_period_index: 0
    }
  end

  @doc """
  Create a new Market with one period from a list of `actors`' names.

  The first half of the names become buyers, the second half sellers, and their
  WTs are spread around a price of 100. `market_model` is meant to choose the WT
  distribution, but is not used yet.
  """
  @spec new([String.t()], integer()) :: t()
  def new(actors, market_model)
      when is_integer(market_model) and is_list(actors) do
    {buyers, sellers} =
      actors
      |> spread_actors_between_sellers_and_buyers()
      |> build_wts(market_model)

    period = Period.new(buyers ++ sellers)

    %__MODULE__{
      buyers: buyers,
      sellers: sellers,
      periods: [period],
      step: :preparation,
      market_model: market_model,
      active_period_index: 0
    }
  end

  @spec spread_actors_between_sellers_and_buyers([String.t()]) :: {[String.t()], [String.t()]}
  defp spread_actors_between_sellers_and_buyers(actors) do
    half = div(length(actors), 2)

    actors
    |> Enum.split(half)
  end

  @spec build_wts({[String.t()], [String.t()]}, integer()) :: {[Actor.t()], [Actor.t()]}
  defp build_wts({buyers, sellers}, _market_model) do
    price = 100
    step = 2
    {create_buyers(buyers, price, step), create_sellers(sellers, price, step)}
  end

  @spec create_buyers([String.t()], integer(), number()) :: [Actor.t()]
  defp create_buyers(buyers, price, step) do
    start = price + div(length(buyers), 2) * step

    buyers
    |> Enum.map_reduce(start, fn name, wt ->
      {Actor.new(:buyer, name, wt), wt - step}
    end)
    |> elem(0)
  end

  @spec create_sellers([String.t()], integer(), number()) :: [Actor.t()]
  defp create_sellers(sellers, price, step) do
    start = price - div(length(sellers), 2) * step

    sellers
    |> Enum.map_reduce(start, fn name, wt ->
      {Actor.new(:seller, name, wt), wt + step}
    end)
    |> elem(0)
  end

  @doc """
  Create a new Market from the buyers, sellers and market model of another
  market. The periods are reset to one empty period and the step to
  `:preparation`.
  """
  @spec new(t()) :: t()
  def new(%__MODULE__{sellers: sellers, buyers: buyers, market_model: market_model} = _) do
    new(buyers, sellers, market_model)
  end

  defimpl Ecosim.Sim.SimulationProtocol do
    @doc """
    Update the market according to `command` (see `t:Ecosim.Sim.Market.command/0`)
    and its `params`:

    - `:add_period`: add a new period with all the buyers and sellers and make
      it the active one. No params.
    - `:undo`: remove the last action of the active period. If it was a
      transaction, both actors get back to the period. No params.
    - `:step_back`, `:step_forward`: move between the `:preparation`, `:sim`
      and `:result` steps. Nothing happens past the first or last step. No params.
    - `:set_actors`: replace the buyers and sellers, e.g. from an uploaded
      actors file. Only allowed in `:preparation`, since it resets the periods.
      Params: `%{buyers: [Actor.t()], sellers: [Actor.t()]}`.
    - `:restart_sim`: start over with the same actors. No params.
    - `:change_active_period`: params `%{period: index}`, `index` starting at 0.
    - `:select_model`: params `%{market_model: 1 | 2 | 3}`.
    - `:offer`: an actor offers a price. It is recorded as `:buy_at` for a
      buyer and `:sell_at` for a seller. Params: `%{actor: Actor.t(), price: number()}`.
    - `:accept`: record a transaction between a buyer and a seller and remove
      both from the active period. Params:
      `%{buyer: Actor.t(), seller: Actor.t(), price: number()}`.

    An `:offer` or `:accept` involving an actor that is no longer in the active
    period leaves the market unchanged.

    ### Errors
    - `:price_not_in_wt`: the price is above a buyer's WTB or below a seller's WTA.
    - `:not_in_preparation`: `:set_actors` outside the `:preparation` step.
    - `:out_of_range`: `:change_active_period` with an unknown period.
    - `:market_model_does_not_exists`: `:select_model` with an unknown model.
    """
    @spec update(@for.t(), :restart_sim, map()) :: {:ok, @for.t()}
    @spec update(@for.t(), :add_period, map()) :: {:ok, @for.t()}
    @spec update(@for.t(), :undo, map()) :: {:ok, @for.t()}
    @spec update(@for.t(), :step_back, map()) :: {:ok, @for.t()}
    @spec update(@for.t(), :step_forward, map()) :: {:ok, @for.t()}
    # @spec update(@for.t(), :add_actor, add_actor_params()) :: {:ok, @for.t()}
    @spec update(@for.t(), :select_model, @for.select_model_params()) ::
            {:ok, @for.t()} | {:error, :market_model_does_not_exists}
    @spec update(@for.t(), :accept, @for.accept_params()) ::
            {:ok, @for.t()} | {:error, :price_not_in_wt}
    @spec update(@for.t(), :offer, Action.offer_params()) ::
            {:ok, @for.t()} | {:error, :price_not_in_wt}

    @spec update(@for.t(), :change_active_period, @for.change_active_period_params()) ::
            {:ok, @for.t()} | {:error, :out_of_range}

    @spec update(@for.t(), :set_actors, @for.set_actors_params()) ::
            {:ok, @for.t()} | {:error, :not_in_preparation}

    def update(%@for{} = market, :add_period, _params) do
      {:ok,
       %@for{
         market
         | periods:
             List.insert_at(market.periods, -1, Period.new(market.buyers ++ market.sellers)),
           active_period_index: market.active_period_index + 1
       }}
    end

    def update(%@for{} = market, :undo, _params) do
      {:ok, undo(market)}
    end

    def update(%@for{step: :preparation} = market, :step_back, _params) do
      {
        :ok,
        market
      }
    end

    def update(%@for{step: :sim} = market, :step_back, _params) do
      {:ok,
       %@for{
         market
         | step: :preparation
       }}
    end

    def update(%@for{step: :result} = market, :step_back, _params) do
      {:ok,
       %@for{
         market
         | step: :sim
       }}
    end

    def update(%@for{step: :preparation} = market, :step_forward, _params) do
      {:ok,
       %@for{
         market
         | step: :sim
       }}
    end

    def update(%@for{step: :sim} = market, :step_forward, _params) do
      {:ok,
       %@for{
         market
         | step: :result
       }}
    end

    def update(%@for{step: :result} = market, :step_forward, _params) do
      {
        :ok,
        %@for{
          market
          | step: :result
        }
      }
    end

    # Replace the buyers and sellers, e.g. from an uploaded actors file. Only
    # allowed before the simulation starts, since it resets the periods.
    def update(%@for{step: :preparation} = market, :set_actors, %{
          buyers: buyers,
          sellers: sellers
        }) do
      {:ok, @for.new(buyers, sellers, market.market_model)}
    end

    def update(%@for{}, :set_actors, _params), do: {:error, :not_in_preparation}

    def update(%@for{} = market, :restart_sim, _params) do
      {:ok, @for.new(market)}
    end

    def update(%@for{periods: periods} = market, :change_active_period, %{
          period: period_index
        })
        when period_index >= 0 and period_index < length(periods) do
      {
        :ok,
        %@for{
          market
          | active_period_index: period_index
        }
      }
    end

    def update(%@for{} = _, :change_active_period, _), do: {:error, :out_of_range}

    def update(%@for{} = market, :select_model, %{market_model: market_model})
        when market_model in [1, 2, 3] do
      {:ok,
       %@for{
         market
         | market_model: market_model
       }}
    end

    def update(%@for{} = _, :select_model, %{market_model: market_model})
        when market_model not in [1, 2, 3] do
      {:error, :market_model_does_not_exists}
    end

    def update(
          %@for{} = market,
          :accept,
          %{buyer: buyer, seller: seller, price: price}
        ) do
      period_index = market.active_period_index

      if check_wt(buyer, price) && check_wt(seller, price) do
        {:ok,
         %@for{
           market
           | periods:
               List.update_at(market.periods, period_index, fn period ->
                 Period.add_action(period, :accept, %{actors: [seller, buyer], price: price})
               end)
         }}
      else
        {:error, :price_not_in_wt}
      end
    end

    def update(%@for{} = market, :offer, %{actor: actor, price: price} = params) do
      period_index = market.active_period_index
      action = get_specific_action(market, actor)

      if Actor.price_regarding_wt?(actor, price) do
        {:ok,
         %{
           market
           | periods:
               List.update_at(market.periods, period_index, fn period ->
                 Period.add_action(period, action, params)
               end)
         }}
      else
        {:error, :price_not_in_wt}
      end
    end

    @spec check_wt(Actor.t(), number()) :: boolean()
    defp check_wt(%Actor{type: :buyer, wt: wt}, price), do: price <= wt
    defp check_wt(%Actor{type: :seller, wt: wt}, price), do: price >= wt

    @spec get_specific_action(@for.t(), Actor.t()) :: :sell_at | :buy_at
    defp get_specific_action(%@for{} = market, actor) do
      if actor in market.buyers, do: :buy_at, else: :sell_at
    end

    @doc """
    Return information on the market, adapted to its step:

    - `:preparation`: the actors and the market model.
    - `:sim`: the offers, transactions and actors of the active period, plus
      the period count and the active period index.
    - `:result`: the transactions of every period and the plots data.
    """
    @spec info(@for.t()) :: @for.preparation_info() | @for.sim_info() | @for.result_info()
    def info(
          %@for{
            step: :preparation,
            sellers: sellers,
            buyers: buyers,
            market_model: market_model
          } =
            _
        ) do
      %{
        actors: sellers ++ buyers,
        market_model: market_model,
        step: :preparation
      }
    end

    def info(%@for{step: :sim} = market) do
      active_period(market)
      |> Period.info()
      |> Map.merge(%{
        periods_length: length(market.periods),
        active_period_index: market.active_period_index,
        actors: market.sellers ++ market.buyers,
        step: market.step
      })
    end

    def info(%@for{step: :result} = market) do
      %{
        step: market.step,
        transactions: transactions_per_period(market),
        market_plot: market_plot_data(market),
        price_per_transaction_plot: price_per_transaction_plot(market),
        transactions_per_period_plot: transaction_per_period_plot_data(market)
      }
    end

    @spec active_period(@for.t()) :: Period.t()
    defp active_period(%@for{} = market) do
      Enum.at(market.periods, market.active_period_index)
    end

    @spec undo(@for.t()) :: @for.t()
    defp undo(%@for{} = market) do
      period_index = market.active_period_index

      periods =
        List.update_at(market.periods, period_index, fn period ->
          period |> Period.remove_last_action()
        end)

      %{market | periods: periods}
    end

    @spec transactions_per_period(@for.t()) :: [{non_neg_integer(), [@for.transaction()]}]
    defp transactions_per_period(%@for{} = market) do
      market.periods
      |> Enum.with_index(fn entry, idx ->
        {idx, Period.info(entry) |> Map.get(:transactions)}
      end)
    end

    # Supply and demand curves: [buyers, sellers], one point per actor.
    @spec market_plot_data(@for.t()) :: [[@for.point()]]
    defp market_plot_data(%@for{} = market) do
      sellers =
        Enum.map(market.sellers, & &1.wt)
        |> Enum.sort()
        |> Enum.with_index(fn wt, idx ->
          %{x: idx + 1, y: wt}
        end)

      {buyers, _} =
        Enum.map(market.buyers, & &1.wt)
        |> Enum.sort()
        |> Enum.map_reduce(length(market.buyers), fn wt, acc ->
          {%{x: acc, y: wt}, acc - 1}
        end)

      [buyers, sellers]
    end

    @spec price_per_transaction_plot(@for.t()) :: [@for.point()]
    defp price_per_transaction_plot(%@for{} = market) do
      Enum.flat_map(market.periods, & &1.actions)
      |> Enum.filter(&(&1.action == :transact))
      |> Enum.with_index(fn %{params: %{price: price}} = _, idx ->
        %{x: idx + 1, y: price}
      end)
    end

    @spec transaction_per_period_plot_data(@for.t()) :: [@for.point()]
    defp transaction_per_period_plot_data(%@for{} = market) do
      market.periods
      |> Enum.with_index(fn period, idx ->
        quantity =
          Enum.filter(period.actions, &(&1.action == :transact))
          |> length()

        %{x: idx + 1, y: quantity}
      end)
    end

    @spec bot_action(@for.t(), String.t()) :: {:ok, atom(), map()} | :skip | :stop
    def bot_action(%@for{step: step} = market, bot_name) when step == :sim do
      case bot_active?(market, bot_name) do
        {:ok, actor} -> action(market, actor)
        _ -> :skip
      end
    end

    def bot_action(%@for{step: step} = _, _) when step in [:preparation, :result], do: :skip

    @spec bot_active?(@for.t(), String.t()) :: {:ok, Actor.t()} | :inactive
    defp bot_active?(%@for{} = market, bot_name) do
      active_period(market)
      |> Period.info()
      |> Map.get(:active_actors)
      |> Enum.find(:inactive, &(&1.name == bot_name))
      |> then(&if &1 != :inactive, do: {:ok, &1}, else: &1)
    end

    @spec action(@for.t(), Actor.t()) :: tuple()
    defp action(%@for{} = market, %Actor{} = actor) do
      case try_to_take_an_offer(market, actor) do
        {:take, offer} -> {:ok, :accept, create_accept_params(market, actor, offer)}
        :offer -> {:ok, :offer, create_offer_params(market, actor)}
      end
    end

    # @spec try_to_take_an_offer() ::
    defp try_to_take_an_offer(market, %Actor{type: :buyer, wt: wt}) do
      if offer?(market, :seller) && take_or_offer() do
        offer = info_from_active_period(market) |> Map.get(:buyers) |> List.first()
        if offer.price > wt, do: :offer, else: {:take, offer}
      else
        :offer
      end
    end

    defp try_to_take_an_offer(market, %Actor{type: :seller, wt: wt}) do
      if offer?(market, :buyer) && take_or_offer() do
        offer = info_from_active_period(market) |> Map.get(:buyers) |> List.first()
        if offer.price < wt, do: :offer, else: {:take, offer}
      else
        :offer
      end
    end

    # Returns true if there is a buyer's offer
    defp offer?(%@for{} = market, :buyer) do
      info_from_active_period(market)
      |> Map.get(:buyers)
      |> then(&(length(&1) > 0))
    end

    # Returns true if there is a sellers's offer
    defp offer?(%@for{} = market, :seller) do
      info_from_active_period(market)
      |> Map.get(:sellers)
      |> then(&(length(&1) > 0))
    end

    defp take_or_offer() do
      if :rand.uniform(2) == 1, do: :take, else: :offer
    end

    defp info_from_active_period(%@for{} = market) do
      active_period(market) |> Period.info()
    end

    # @spec create_offer_params() ::
    defp create_offer_params(%@for{} = market, %Actor{} = actor) do
      %{actor: actor, price: price(market, actor)}
    end

    # @spec price() ::
    defp price(%@for{} = market, %Actor{type: :seller} = actor) do
      last_actor_offer =
        market
        |> info_from_active_period()
        |> Map.get(:sellers)
        |> Enum.find(&(&1.name == actor.name))

      if last_actor_offer == nil do
        actor.wt + :rand.uniform(15)
      else
        if last_actor_offer.price == actor.wt, do: actor.wt, else: last_actor_offer.price - 1
      end
    end

    # @spec price() ::
    defp price(%@for{} = market, %Actor{type: :buyer} = actor) do
      last_actor_offer =
        market
        |> info_from_active_period()
        |> Map.get(:buyers)
        |> Enum.find(&(&1.name == actor.name))

      if last_actor_offer == nil do
        actor.wt - :rand.uniform(15)
      else
        if last_actor_offer.price == actor.wt, do: actor.wt, else: last_actor_offer.price + 1
      end
    end

    # @spec create_accept_params() ::
    defp create_accept_params(%@for{} = market, %Actor{type: :seller} = actor, offer) do
      buyer = market.buyers |> Enum.find(&(&1 == offer.name))
      %{buyer: buyer, seller: actor, price: offer.price}
    end

    defp create_accept_params(%@for{} = market, %Actor{type: :buyer} = actor, offer) do
      seller = market.sellers |> Enum.find(&(&1 == offer.name))
      %{seller: seller, buyer: actor, price: offer.price}
    end
  end
end

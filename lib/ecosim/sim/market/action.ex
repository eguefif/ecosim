defmodule Ecosim.Sim.Market.Action do
  @moduledoc """
  An action is made in a Market's period. There are three types:
  - `:sell_at`, with `t:offer_params/0`: a seller offers to sell at a price.
  - `:buy_at`, with `t:offer_params/0`: a buyer offers to buy at a price.
  - `:transact`, with `t:accept_params/0`: a buyer and a seller agreed on a
    price. It is created from an `:accept`.
  """
  defstruct [:action, params: %{}]

  alias Ecosim.Sim.Market.Actor

  @type t() :: %__MODULE__{
          action: :buy_at | :sell_at | :transact,
          params: map()
        }

  @type offer_params() :: %{actor: Actor.t(), price: number()}
  @type accept_params() :: %{actors: [Actor.t()], price: number()}

  @doc """
  Create a new action from an action name and its params.

  `:accept` creates a `:transact` action.
  """
  @spec new(:accept, accept_params()) :: t()
  @spec new(:sell_at | :buy_at, offer_params()) :: t()
  def new(:accept, params) do
    %__MODULE__{
      action: :transact,
      params: params
    }
  end

  def new(action, params) when action in [:sell_at, :buy_at] do
    %__MODULE__{
      action: action,
      params: params
    }
  end

  @doc """
  Return the actor of an offer (`:buy_at` or `:sell_at`), or `nil` for a
  transaction.
  """
  @spec get_actor(t()) :: Actor.t() | nil
  def get_actor(%__MODULE__{} = action) do
    Map.get(action.params, :actor)
  end

  @doc """
  Return the buyer's name, the seller's name and the price of a transaction,
  whatever the order of its actors.
  """
  @spec transaction(t()) :: %{buyer: String.t(), seller: String.t(), price: number()}
  def transaction(%__MODULE__{params: %{actors: [actor1, actor2], price: price}})
      when actor1.type == :buyer do
    %{buyer: actor1.name, seller: actor2.name, price: price}
  end

  def transaction(%__MODULE__{params: %{actors: [actor1, actor2], price: price}})
      when actor2.type == :buyer do
    %{buyer: actor2.name, seller: actor1.name, price: price}
  end

  @doc """
  Return true if the action is a transaction between two actors.
  """
  @spec is_transaction(t()) :: boolean()
  def is_transaction(%__MODULE__{} = action) do
    action.action == :transact
  end

  @doc """
  Return true if the action is an offer (`:buy_at` or `:sell_at`).
  """
  @spec is_offer(t()) :: boolean()
  def is_offer(%__MODULE__{} = action) do
    action.action in [:buy_at, :sell_at]
  end

  @doc """
  Return the price for the action.
  """
  @spec price(t()) :: number()
  def price(%__MODULE__{params: %{price: price}}), do: price
end

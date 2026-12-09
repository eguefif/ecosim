defmodule Ecosim.Market.BotActionTest do
  use ExUnit.Case, async: true

  alias Ecosim.Sim.Market
  alias Ecosim.Sim.Market.Actor
  alias Ecosim.Sim.SimulationProtocol

  # bot_action/2 is random (take or offer, offer price), so the properties are
  # checked over several runs.
  @runs 50

  setup do
    buyers = [
      Actor.new(:buyer, "b1", 104),
      Actor.new(:buyer, "b2", 102),
      Actor.new(:buyer, "b3", 100)
    ]

    sellers = [
      Actor.new(:seller, "s1", 96),
      Actor.new(:seller, "s2", 98),
      Actor.new(:seller, "s3", 100)
    ]

    market = Market.new(buyers, sellers, 1)
    {:ok, sim_market} = SimulationProtocol.update(market, :step_forward, %{})

    [market: market, sim_market: sim_market, buyers: buyers, sellers: sellers]
  end

  describe "bot_action/2 with no offers and no transactions" do
    test "the market starts with no offers and no transactions", %{sim_market: market} do
      info = SimulationProtocol.info(market)

      assert info.buyers == []
      assert info.sellers == []
      assert info.transactions == []
    end

    test "a buyer bot makes an offer", %{sim_market: market, buyers: buyers} do
      for buyer <- buyers, _ <- 1..@runs do
        assert {:ok, :offer, %{actor: actor, price: price}} =
                 SimulationProtocol.bot_action(market, buyer.name)

        assert actor == buyer
        assert is_number(price)
      end
    end

    test "a seller bot makes an offer", %{sim_market: market, sellers: sellers} do
      for seller <- sellers, _ <- 1..@runs do
        assert {:ok, :offer, %{actor: actor, price: price}} =
                 SimulationProtocol.bot_action(market, seller.name)

        assert actor == seller
        assert is_number(price)
      end
    end

    test "a buyer bot never offers above their WTB", %{sim_market: market, buyers: buyers} do
      for buyer <- buyers, _ <- 1..@runs do
        {:ok, :offer, %{price: price}} = SimulationProtocol.bot_action(market, buyer.name)

        assert price <= buyer.wt
      end
    end

    test "a seller bot never offers below their WTA", %{sim_market: market, sellers: sellers} do
      for seller <- sellers, _ <- 1..@runs do
        {:ok, :offer, %{price: price}} = SimulationProtocol.bot_action(market, seller.name)

        assert price >= seller.wt
      end
    end

    test "the action is accepted by update/3", %{
      sim_market: market,
      buyers: buyers,
      sellers: sellers
    } do
      for actor <- buyers ++ sellers, _ <- 1..@runs do
        {:ok, command, params} = SimulationProtocol.bot_action(market, actor.name)

        assert {:ok, %Market{}} = SimulationProtocol.update(market, command, params)
      end
    end

    test "a name that is not an actor of the market skips", %{sim_market: market} do
      assert SimulationProtocol.bot_action(market, "not a bot") == :skip
    end
  end

  describe "bot_action/2 over several rounds" do
    @rounds 15

    test "bots make transactions after #{@rounds} rounds", %{
      sim_market: market,
      buyers: buyers,
      sellers: sellers
    } do
      bot_names = Enum.map(buyers ++ sellers, & &1.name)

      market = Enum.reduce(1..@rounds, market, fn _, market -> play_round(market, bot_names) end)

      assert SimulationProtocol.info(market).transactions != []
    end
  end

  # Every bot plays once, in a random order like the bot ticks would. An action
  # the market rejects leaves it unchanged, as `SimServer.bot_action/2` does.
  defp play_round(market, bot_names) do
    bot_names
    |> Enum.shuffle()
    |> Enum.reduce(market, fn name, market ->
      with {:ok, command, params} <- SimulationProtocol.bot_action(market, name),
           {:ok, market} <- SimulationProtocol.update(market, command, params) do
        market
      else
        _ -> market
      end
    end)
  end

  describe "bot_action/2 outside the :sim step" do
    test "skips during :preparation", %{market: market, buyers: [buyer | _]} do
      assert market.step == :preparation
      assert SimulationProtocol.bot_action(market, buyer.name) == :skip
    end

    test "skips during :result, since the teacher can go back to :sim", %{
      sim_market: market,
      sellers: [seller | _]
    } do
      {:ok, market} = SimulationProtocol.update(market, :step_forward, %{})

      assert market.step == :result
      assert SimulationProtocol.bot_action(market, seller.name) == :skip
    end
  end
end

defmodule Ecosim.DemandTest do
  use ExUnit.Case, async: true

  alias Ecosim.Sim.Demand
  alias Ecosim.Sim.SimulationProtocol, as: Sim

  doctest Ecosim.Sim.Demand

  defp update!(sim, command, params \\ %{}) do
    {:ok, sim} = Sim.update(sim, command, params)
    sim
  end

  defp with_items(names) do
    Enum.reduce(names, Demand.new(), &update!(&2, :add_item, %{name: &1}))
  end

  defp started(names), do: names |> with_items() |> update!(:step_forward)

  defp bid(sim, name, price), do: update!(sim, :bid, %{participant: name, price: price})

  describe "preparation" do
    test "a new simulation is in preparation without items" do
      assert %{step: :preparation, items: []} = Sim.info(Demand.new())
    end

    test "add_item appends items with unique ids and trimmed names" do
      sim = with_items(["Coffee", "  Book "])
      assert %{items: [%{id: 1, name: "Coffee"}, %{id: 2, name: "Book"}]} = Sim.info(sim)
    end

    test "add_item rejects empty and duplicate names, case ignored" do
      sim = with_items(["Coffee"])
      assert {:error, :empty_name} = Sim.update(sim, :add_item, %{name: "  "})
      assert {:error, :duplicate_item} = Sim.update(sim, :add_item, %{name: "coffee"})
    end

    test "remove_item removes the item and ids are not reused" do
      sim = with_items(["Coffee", "Book"]) |> update!(:remove_item, %{item_id: 1})
      sim = update!(sim, :add_item, %{name: "Tea"})
      assert %{items: [%{id: 2, name: "Book"}, %{id: 3, name: "Tea"}]} = Sim.info(sim)
    end

    test "items cannot change outside preparation" do
      sim = started(["Coffee"])
      assert {:error, :not_in_preparation} = Sim.update(sim, :add_item, %{name: "Tea"})
      assert {:error, :not_in_preparation} = Sim.update(sim, :remove_item, %{item_id: 1})
    end

    test "the simulation cannot start without items" do
      assert {:error, :no_items} = Sim.update(Demand.new(), :step_forward, %{})
    end
  end

  describe "sim" do
    test "starts on the first item" do
      assert %{
               step: :sim,
               current_item: %{name: "Coffee"},
               current_item_index: 0,
               items_count: 2,
               current_bids: %{}
             } = Sim.info(started(["Coffee", "Book"]))
    end

    test "next_item and previous_item move between items and stop at the ends" do
      sim = started(["Coffee", "Book"])
      assert %{current_item_index: 0} = sim |> update!(:previous_item) |> Sim.info()

      sim = update!(sim, :next_item)
      assert %{current_item: %{name: "Book"}, current_item_index: 1} = Sim.info(sim)
      assert %{current_item_index: 1} = sim |> update!(:next_item) |> Sim.info()
      assert %{current_item_index: 0} = sim |> update!(:previous_item) |> Sim.info()
    end

    test "a bid goes to the current item and replaces the participant's previous bid" do
      sim = started(["Coffee", "Book"]) |> bid("Alice", 3) |> bid("Bob", 2) |> bid("Alice", 4)
      assert %{current_bids: %{"Alice" => 4, "Bob" => 2}} = Sim.info(sim)

      sim = update!(sim, :next_item)
      assert %{current_bids: %{}} = Sim.info(sim)

      sim = sim |> bid("Alice", 12) |> update!(:previous_item)
      assert %{current_bids: %{"Alice" => 4, "Bob" => 2}} = Sim.info(sim)
    end

    test "a bid accepts 0 and decimals but rejects negative and non-numeric prices" do
      sim = started(["Coffee"])
      assert {:ok, _} = Sim.update(sim, :bid, %{participant: "Alice", price: 0})
      assert {:ok, _} = Sim.update(sim, :bid, %{participant: "Alice", price: 2.5})
      assert {:error, :invalid_price} = Sim.update(sim, :bid, %{participant: "Alice", price: -1})
      assert {:error, :invalid_price} = Sim.update(sim, :bid, %{participant: "Alice", price: "3"})
    end

    test "a bid for an item that is no longer current is rejected" do
      sim = started(["Coffee", "Book"])
      assert {:ok, _} = Sim.update(sim, :bid, %{participant: "Alice", price: 1, item_id: 1})

      sim = update!(sim, :next_item)

      assert {:error, :item_changed} =
               Sim.update(sim, :bid, %{participant: "Alice", price: 1, item_id: 1})
    end

    test "item navigation and bids are only allowed in the sim step" do
      sim = with_items(["Coffee"])
      assert {:error, :not_in_sim} = Sim.update(sim, :next_item, %{})
      assert {:error, :not_in_sim} = Sim.update(sim, :previous_item, %{})
      assert {:error, :not_in_sim} = Sim.update(sim, :bid, %{participant: "Alice", price: 1})
    end

    test "steps move forward and back, and starting again resets to the first item" do
      sim = started(["Coffee", "Book"]) |> update!(:next_item)
      assert %{step: :result} = sim |> update!(:step_forward) |> Sim.info()

      assert %{step: :result} =
               sim |> update!(:step_forward) |> update!(:step_forward) |> Sim.info()

      assert %{step: :sim} = sim |> update!(:step_forward) |> update!(:step_back) |> Sim.info()

      sim = sim |> update!(:step_back)
      assert %{step: :preparation} = Sim.info(sim)
      assert %{step: :preparation} = sim |> update!(:step_back) |> Sim.info()
      assert %{current_item_index: 0} = sim |> update!(:step_forward) |> Sim.info()
    end

    test "restart_sim removes the bids and goes back to the first item" do
      sim =
        started(["Coffee", "Book"])
        |> bid("Alice", 3)
        |> update!(:next_item)
        |> update!(:step_forward)
        |> update!(:restart_sim)

      assert %{step: :sim, current_item_index: 0, current_bids: %{}, items_count: 2} =
               Sim.info(sim)
    end
  end

  describe "current_bids_count/1" do
    test "counts only the bids of current participants" do
      info = %{current_bids: %{"Alice" => 3, "Gone" => 5}, participants: ["Alice", "Bob"]}
      assert Demand.current_bids_count(info) == 1
    end
  end

  describe "results" do
    test "each item has its bids, schedule, curve and stats" do
      sim =
        started(["Coffee", "Book"])
        |> bid("Alice", 3)
        |> bid("Bob", 5)
        |> bid("Carol", 3)
        |> update!(:step_forward)

      assert %{step: :result, items: [coffee, book]} = Sim.info(sim)

      assert coffee.name == "Coffee"
      assert coffee.bids == %{"Alice" => 3, "Bob" => 5, "Carol" => 3}
      assert coffee.schedule == [%{price: 5, quantity: 1}, %{price: 3, quantity: 3}]
      assert coffee.curve == [%{x: 0, y: 5}, %{x: 1, y: 5}, %{x: 3, y: 3}]
      assert coffee.line == [%{x: 1, y: 5}, %{x: 3, y: 3}]
      assert %{count: 3, min: 3, max: 5, mean: mean} = coffee.stats
      assert_in_delta mean, 11 / 3, 0.0001

      assert %{bids: bids, schedule: [], curve: [], line: [], stats: nil} = book
      assert bids == %{}
    end
  end

  describe "bot_action/2" do
    test "a bot bids once on the current item, between 1 and 20" do
      sim = started(["Coffee"])

      assert {:ok, :bid, %{participant: "Bot", price: price} = params} =
               Sim.bot_action(sim, "Bot")

      assert price in 1..20

      assert :skip = sim |> update!(:bid, params) |> Sim.bot_action("Bot")
    end

    test "bots skip outside the sim step" do
      sim = with_items(["Coffee"])
      assert :skip = Sim.bot_action(sim, "Bot")

      assert :skip =
               sim |> update!(:step_forward) |> update!(:step_forward) |> Sim.bot_action("Bot")
    end
  end
end

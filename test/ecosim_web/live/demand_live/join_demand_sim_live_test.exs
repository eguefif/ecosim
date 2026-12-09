defmodule EcosimWeb.DemandLive.JoinDemandSimLiveTest do
  use EcosimWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Ecosim.Sim.SimServer

  # The test process stands in for the teacher's LiveView: it owns the
  # simulation and drives it with SimServer.update/3.
  setup %{conn: conn} do
    {:ok, sim_id} = SimServer.start()
    :ok = SimServer.set_sim_type(sim_id, :demand)
    :ok = SimServer.set_sim_mode(sim_id, :multi)
    :ok = SimServer.create_simulation(sim_id)
    {:ok, _} = SimServer.update(sim_id, :add_item, %{name: "Coffee"})
    {:ok, _} = SimServer.update(sim_id, :add_item, %{name: "Book"})

    {:ok, view, _html} = live(conn, ~p"/sim/join-demand/#{sim_id}?name=Alice")

    %{view: view, sim_id: sim_id}
  end

  defp bid(view, price) do
    view |> form("#bid-form", bid: %{price: price}) |> render_submit()
  end

  test "joining adds the participant and shows the waiting screen", %{view: view, sim_id: sim_id} do
    assert has_element?(view, "#waiting-screen")
    assert "Alice" in SimServer.sim_participants(sim_id)
  end

  test "the participant bids on the current item and can change the bid",
       %{view: view, sim_id: sim_id} do
    {:ok, _} = SimServer.update(sim_id, :step_forward)
    assert has_element?(view, "#current-item", "Coffee")
    assert has_element?(view, "#item-position", "1 / 2")
    refute has_element?(view, "#my-bid")

    bid(view, "3,5")
    assert has_element?(view, "#my-bid", "3.5")
    assert %{current_bids: %{"Alice" => 3.5}} = SimServer.info(sim_id)

    bid(view, "4")
    assert has_element?(view, "#my-bid", "4")
    assert %{current_bids: %{"Alice" => 4}} = SimServer.info(sim_id)
  end

  test "an invalid price shows an error and records nothing", %{view: view, sim_id: sim_id} do
    {:ok, _} = SimServer.update(sim_id, :step_forward)

    bid(view, "abc")
    assert has_element?(view, "#bid-form", "0 or more")
    assert %{current_bids: bids} = SimServer.info(sim_id)
    assert bids == %{}
  end

  test "the card follows the teacher from item to item", %{view: view, sim_id: sim_id} do
    {:ok, _} = SimServer.update(sim_id, :step_forward)
    bid(view, "4")

    {:ok, _} = SimServer.update(sim_id, :next_item)
    assert has_element?(view, "#current-item", "Book")
    refute has_element?(view, "#my-bid")

    {:ok, _} = SimServer.update(sim_id, :previous_item)
    assert has_element?(view, "#current-item", "Coffee")
    assert has_element?(view, "#my-bid", "4")
    assert has_element?(view, "#bid-form input[name='bid[price]'][value='4']")
  end

  test "the participant sees their budget and cannot go over it", %{view: view, sim_id: sim_id} do
    :ok = SimServer.set_participants(sim_id, ["Alice"])
    {:ok, _} = SimServer.update(sim_id, :set_budget, %{participant: "Alice", budget: 10})
    {:ok, _} = SimServer.update(sim_id, :step_forward)

    assert has_element?(view, "#my-budget", "10")
    assert has_element?(view, "#available-budget", "10")

    bid(view, "6")
    {:ok, _} = SimServer.update(sim_id, :next_item)
    assert has_element?(view, "#available-budget", "4")

    bid(view, "5")
    assert has_element?(view, "#bid-form", "more than you can spend on this item (4)")
    assert %{current_bids: bids} = SimServer.info(sim_id)
    assert bids == %{}

    bid(view, "4")
    assert has_element?(view, "#my-bid", "4")
    assert has_element?(view, "#available-budget", "4")
  end

  test "the results and the end of the simulation are shown", %{view: view, sim_id: sim_id} do
    {:ok, _} = SimServer.update(sim_id, :step_forward)
    {:ok, _} = SimServer.update(sim_id, :step_forward)
    assert has_element?(view, "#results-screen")

    send(view.pid, :simulation_finished)
    assert has_element?(view, "#finished-screen")
  end

  test "an unknown simulation shows an error", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/sim/join-demand/999999?name=Alice")
    assert has_element?(view, "#error-screen")
  end

  test "joining from the join page leads to the demand LiveView", %{conn: conn, sim_id: sim_id} do
    {:ok, view, _html} = live(conn, ~p"/join-sim")

    assert {:error, {:live_redirect, %{to: path}}} =
             view
             |> form("#join-sim-form", join: %{code: sim_id, name: "Bruno"})
             |> render_submit()

    assert path == "/sim/join-demand/#{sim_id}?name=Bruno"
  end
end

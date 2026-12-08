defmodule EcosimWeb.DemandLive.DemandLiveTest do
  use EcosimWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Ecosim.Sim.SimServer

  doctest EcosimWeb.SimLive.DemandLive.Price

  # Starts a demand simulation the way CreateSimLive does, then hands it over
  # to the DemandLive mounted by the test.
  defp start_sim(conn, mode, items \\ []) do
    {:ok, sim_id} = SimServer.start()
    :ok = SimServer.set_sim_type(sim_id, :demand)
    :ok = SimServer.set_sim_mode(sim_id, mode)
    :ok = SimServer.add_participants_to_simulation(sim_id, ["Alice", "Bruno"])
    :ok = SimServer.create_simulation(sim_id)
    for name <- items, do: {:ok, _} = SimServer.update(sim_id, :add_item, %{name: name})

    {:ok, view, _html} = live(conn, ~p"/sim/demand/#{sim_id}")
    {view, sim_id}
  end

  defp add_item(view, name) do
    view |> form("#item-form", item: %{name: name}) |> render_submit()
  end

  describe "preparation" do
    test "items are added and removed, and start needs at least one item", %{conn: conn} do
      {view, _sim_id} = start_sim(conn, :multi)

      assert has_element?(view, "#no-items")
      assert has_element?(view, "#start-demand[disabled]")
      assert has_element?(view, "#participants-count", "2")
      assert has_element?(view, "#join-code")

      add_item(view, "Coffee")
      add_item(view, "Book")
      assert has_element?(view, "#item-1", "Coffee")
      assert has_element?(view, "#item-2", "Book")
      refute has_element?(view, "#start-demand[disabled]")

      view |> element("#remove-item-1") |> render_click()
      refute has_element?(view, "#item-1")
    end

    test "a duplicate item shows an error on the form", %{conn: conn} do
      {view, _sim_id} = start_sim(conn, :multi, ["Coffee"])

      add_item(view, "coffee")
      assert has_element?(view, "#item-form", "already in the list")
      refute has_element?(view, "#item-2")
    end

    test "a participant joining updates the count", %{conn: conn} do
      {view, sim_id} = start_sim(conn, :multi)

      :ok = SimServer.add_participant_to_simulation(sim_id, "Chloé")
      assert has_element?(view, "#participants-count", "3")
    end
  end

  describe "sim" do
    test "shows the current item and counts the bids", %{conn: conn} do
      {view, sim_id} = start_sim(conn, :multi, ["Coffee", "Book"])
      view |> element("#start-demand") |> render_click()

      assert has_element?(view, "#current-item", "Coffee")
      assert has_element?(view, "#item-position", "1 / 2")
      assert has_element?(view, "#bid-count", "0")
      assert has_element?(view, "#prev-item-btn[disabled]")

      {:ok, _} = SimServer.update(sim_id, :bid, %{participant: "Alice", price: 3})
      assert has_element?(view, "#bid-count", "1")
      assert has_element?(view, "#bid-count", "/ 2")
      assert has_element?(view, "#bid-progress[value='1']")
    end

    test "moves between items and offers the results on the last one", %{conn: conn} do
      {view, _sim_id} = start_sim(conn, :multi, ["Coffee", "Book"])
      view |> element("#start-demand") |> render_click()
      refute has_element?(view, "#show-results-btn")

      view |> element("#next-item-btn") |> render_click()
      assert has_element?(view, "#current-item", "Book")
      assert has_element?(view, "#show-results-btn")
      refute has_element?(view, "#next-item-btn")

      view |> element("#prev-item-btn") |> render_click()
      assert has_element?(view, "#current-item", "Coffee")
    end

    test "in one-for-all mode the teacher types the prices", %{conn: conn} do
      {view, _sim_id} = start_sim(conn, :one_for_all, ["Coffee"])
      view |> element("#start-demand") |> render_click()

      view
      |> form("#teacher-bid-form-0", %{participant: "Alice", price: "2,5"})
      |> render_submit()

      assert has_element?(view, "#bid-count", "1")
      assert has_element?(view, "#teacher-bid-price-0[value='2.5']")

      view |> form("#teacher-bid-form-1", %{participant: "Bruno", price: "-3"}) |> render_submit()
      assert has_element?(view, "#flash-error")
      assert has_element?(view, "#bid-count", "1")
    end
  end

  describe "results" do
    test "show a demand curve per item and the raw bids", %{conn: conn} do
      {view, sim_id} = start_sim(conn, :multi, ["Coffee", "Book"])
      view |> element("#start-demand") |> render_click()
      {:ok, _} = SimServer.update(sim_id, :bid, %{participant: "Alice", price: 3})
      view |> element("#next-item-btn") |> render_click()
      view |> element("#show-results-btn") |> render_click()

      assert has_element?(view, "#download-bids[download='demand-bids.csv']")
      refute has_element?(view, "#demand-chart-all")
      assert has_element?(view, "#demand-chart-1-steps")
      assert has_element?(view, "#chart-style-1-steps.tab-active")

      view |> element("#chart-style-1-line") |> render_click()
      assert has_element?(view, "#demand-chart-1-line")
      refute has_element?(view, "#demand-chart-1-steps")
      assert has_element?(view, "#chart-style-1-line.tab-active")
      assert has_element?(view, "#demand-chart-2-empty")

      view |> element("input[phx-value-tab='raw']") |> render_click()
      assert has_element?(view, "#raw-bids-table td", "Alice")
      assert has_element?(view, "#schedule-1 td", "3")
    end

    test "run again goes back to the first item without bids", %{conn: conn} do
      {view, sim_id} = start_sim(conn, :multi, ["Coffee"])
      view |> element("#start-demand") |> render_click()
      {:ok, _} = SimServer.update(sim_id, :bid, %{participant: "Alice", price: 3})
      view |> element("#show-results-btn") |> render_click()

      view |> element("#restart-sim") |> render_click()
      assert has_element?(view, "#current-item", "Coffee")
      assert has_element?(view, "#bid-count", "0")
    end
  end
end

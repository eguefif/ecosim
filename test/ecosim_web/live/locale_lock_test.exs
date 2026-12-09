defmodule EcosimWeb.LocaleLockTest do
  use EcosimWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Ecosim.Sim.SimServer

  # Switching language reloads the page, which stops a running simulation, so
  # pages that run one render the lock that disables the language toggle.

  defp start_sim(type) do
    {:ok, sim_id} = SimServer.start()
    :ok = SimServer.set_sim_type(sim_id, type)
    :ok = SimServer.set_sim_mode(sim_id, :multi)
    :ok = SimServer.add_participants_to_simulation(sim_id, ["Alice", "Bruno"])
    :ok = SimServer.create_simulation(sim_id)
    sim_id
  end

  test "pages without a simulation keep the language toggle", %{conn: conn} do
    for path <- [~p"/", ~p"/join-sim"] do
      {:ok, view, _html} = live(conn, path)
      refute has_element?(view, "#locale-lock"), path
    end
  end

  test "the create page locks the language toggle", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/create-sim")
    assert has_element?(view, "#locale-lock[phx-hook]")
  end

  test "demand simulation pages lock the language toggle", %{conn: conn} do
    sim_id = start_sim(:demand)

    for path <- [~p"/sim/demand/#{sim_id}", ~p"/sim/join-demand/#{sim_id}?name=Chloé"] do
      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#locale-lock"), path
    end
  end

  test "market simulation pages lock the language toggle", %{conn: conn} do
    sim_id = start_sim(:market)

    {:ok, view, _html} = live(conn, ~p"/sim/market/#{sim_id}")
    assert has_element?(view, "#locale-lock")

    {:ok, view, _html} = live(conn, ~p"/sim/join-market/#{sim_id}?name=Alice")
    assert has_element?(view, "#locale-lock")
  end
end

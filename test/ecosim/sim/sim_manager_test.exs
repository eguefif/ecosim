defmodule Ecosim.Sim.SimManagerTest do
  use ExUnit.Case, async: true

  alias Ecosim.Sim.SimManager

  # A process standing in for a LiveView; it stays alive until the test ends.
  defp liveview do
    spawn_link(fn ->
      receive do
        :stop -> :ok
      end
    end)
  end

  defp new_sim do
    SimManager.new(1, liveview())
  end

  defp join(sim, name) do
    {:ok, sim} = add(sim, name)
    SimManager.monitor_participant_liveview(sim, name, liveview())
  end

  defp add(sim, name) do
    case SimManager.add_participant(sim, name) do
      {:error, _} = error -> error
      sim -> {:ok, sim}
    end
  end

  defp ref_of(sim, name, index) do
    sim.participants_liveviews
    |> Enum.filter(&(&1.name == name))
    |> Enum.at(index)
    |> Map.fetch!(:ref)
  end

  describe "demand simulation" do
    test "set_sim/2 accepts the known type names from the client" do
      assert %{type: :demand} = SimManager.set_sim(new_sim(), "demand")
      assert %{type: :market} = SimManager.set_sim(new_sim(), "market")
      assert_raise FunctionClauseError, fn -> SimManager.set_sim(new_sim(), "unknown") end
    end

    test "create_simulation/1 builds a demand simulation and info/1 adds the participants" do
      sim =
        new_sim()
        |> SimManager.set_sim(:demand)
        |> join("Alice")
        |> SimManager.create_simulation()

      assert %{step: :preparation, items: [], participants: ["Alice"]} = SimManager.info(sim)

      sim = SimManager.update(sim, :add_item, %{name: "Coffee"})
      assert %{items: [%{name: "Coffee"}]} = SimManager.info(sim)
    end

    test "route_path/1,2 point to the demand LiveViews" do
      sim = SimManager.set_sim(new_sim(), :demand)
      assert SimManager.route_path(sim) == "/sim/demand/1"
      assert SimManager.route_path(sim, "Jean Paul") == "/sim/join-demand/1?name=Jean+Paul"
    end
  end

  describe "remove_participant_from_ref/2" do
    test "removes the participant when its only LiveView goes down" do
      sim = new_sim() |> join("Manu")

      assert {:removed, sim} = SimManager.remove_participant_from_ref(sim, ref_of(sim, "Manu", 0))
      assert sim.participants == []
      assert sim.participants_liveviews == []
    end

    test "keeps the participant while another LiveView with the same name is monitored" do
      sim = new_sim() |> join("Manu")
      # The refreshed page mounts before the old one goes down.
      sim = SimManager.monitor_participant_liveview(sim, "Manu", liveview())
      old_ref = ref_of(sim, "Manu", 0)

      assert {:kept, sim} = SimManager.remove_participant_from_ref(sim, old_ref)
      assert sim.participants == ["Manu"]
      assert [%{name: "Manu"}] = sim.participants_liveviews
      assert {:error, :participant_already_present} = add(sim, "Manu")
    end

    test "ignores an unknown ref" do
      sim = new_sim() |> join("Manu")

      assert {:kept, ^sim} = SimManager.remove_participant_from_ref(sim, make_ref())
    end
  end

  describe "demonitor_participant_liveview/2" do
    test "drops every monitored LiveView of the participant and keeps the name" do
      sim = new_sim() |> join("Manu") |> join("Alex")
      sim = SimManager.monitor_participant_liveview(sim, "Manu", liveview())

      sim = SimManager.demonitor_participant_liveview(sim, "Manu")

      assert [%{name: "Alex"}] = sim.participants_liveviews
      assert sim.participants == ["Manu", "Alex"]
    end

    test "does nothing when no LiveView is monitored for the name" do
      sim = new_sim() |> join("Alex")

      assert SimManager.demonitor_participant_liveview(sim, "Manu") == sim
    end
  end
end

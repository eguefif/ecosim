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

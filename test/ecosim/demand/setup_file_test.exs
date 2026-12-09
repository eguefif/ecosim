defmodule Ecosim.Demand.SetupFileTest do
  use ExUnit.Case, async: true

  alias Ecosim.Sim.Demand.SetupFile

  @setup %{items: ["Coffee", "Book"], default_budget: 50, budgets: %{"Alice" => 80.5}}

  test "a setup is read back as it was written" do
    assert {:ok, @setup} = @setup |> SetupFile.encode() |> SetupFile.decode()
  end

  test "the file is readable JSON that names the simulation" do
    content = SetupFile.encode(@setup)
    assert content =~ ~s("simulation": "demand")
    assert content =~ ~s("items": [\n    "Coffee",)
  end

  test "default_budget and budgets are optional" do
    assert {:ok, %{items: ["Tea"], default_budget: 100, budgets: budgets}} =
             SetupFile.decode(~s({"simulation": "demand", "items": ["Tea"]}))

    assert budgets == %{}
  end

  test "invalid files are rejected with a reason" do
    assert {:error, :invalid_json} = SetupFile.decode("not json")
    assert {:error, :invalid_json} = SetupFile.decode("[1, 2]")
    assert {:error, :wrong_simulation} = SetupFile.decode(~s({"simulation": "market"}))
    assert {:error, :no_items} = SetupFile.decode(~s({"simulation": "demand", "items": []}))

    assert {:error, :invalid_items} =
             SetupFile.decode(~s({"simulation": "demand", "items": ["Tea", 3]}))

    assert {:error, :invalid_budget} =
             SetupFile.decode(
               ~s({"simulation": "demand", "items": ["Tea"], "default_budget": -1})
             )

    assert {:error, :invalid_budget} =
             SetupFile.decode(
               ~s({"simulation": "demand", "items": ["Tea"], "budgets": {"A": "x"}})
             )
  end
end

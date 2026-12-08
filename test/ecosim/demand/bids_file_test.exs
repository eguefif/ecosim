defmodule Ecosim.Demand.BidsFileTest do
  use ExUnit.Case, async: true

  alias Ecosim.Sim.Demand.BidsFile

  describe "encode/1" do
    test "writes a header and one line per bid, items in order and participants sorted" do
      items = [
        %{name: "Coffee", bids: %{"Bruno" => 2.5, "Alice" => 3}},
        %{name: "Tea", bids: %{}},
        %{name: "Book", bids: %{"Alice" => 12.0}}
      ]

      assert BidsFile.encode(items) ==
               """
               item,participant,price
               Coffee,Alice,3
               Coffee,Bruno,2.5
               Book,Alice,12
               """
    end

    test "quotes fields that contain a comma or a quote" do
      items = [%{name: "Tea, green", bids: %{~s(Al "Bo") => 1}}]

      assert BidsFile.encode(items) ==
               """
               item,participant,price
               "Tea, green","Al ""Bo\""",1
               """
    end

    test "writes only the header without bids" do
      assert BidsFile.encode([]) == "item,participant,price\n"
    end
  end
end

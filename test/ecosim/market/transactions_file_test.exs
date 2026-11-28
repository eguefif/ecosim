defmodule Ecosim.Market.TransactionsFileTest do
  use ExUnit.Case, async: true

  alias Ecosim.Sim.Market.TransactionsFile

  describe "encode/1" do
    test "writes a header and one line per transaction, periods starting at 1" do
      transactions = [
        {0,
         [
           %{buyer: "Alice", seller: "Mallory", price: 103},
           %{buyer: "Eve", seller: "Grace", price: 96.5}
         ]},
        {1, []},
        {2, [%{buyer: "Bob", seller: "Heidi", price: 100.0}]}
      ]

      assert TransactionsFile.encode(transactions) ==
               """
               period,transaction,buyer,seller,price
               1,1,Alice,Mallory,103
               1,2,Eve,Grace,96.5
               3,1,Bob,Heidi,100
               """
    end

    test "quotes names that contain a comma or a quote" do
      transactions = [{0, [%{buyer: "Doe, Jane", seller: ~s(Al "Bo"), price: 100}]}]

      assert TransactionsFile.encode(transactions) ==
               ~s(period,transaction,buyer,seller,price\n1,1,"Doe, Jane","Al ""Bo""",100\n)
    end

    test "writes only the header when there are no transactions" do
      assert TransactionsFile.encode([]) == "period,transaction,buyer,seller,price\n"
    end
  end
end

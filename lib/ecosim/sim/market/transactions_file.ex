defmodule Ecosim.Sim.Market.TransactionsFile do
  @moduledoc """
  Writes the market's transactions as a CSV file, one transaction per line.

      period,transaction,buyer,seller,price
      1,1,Alice,Mallory,103
      1,2,Eve,Grace,96
      2,1,Alice,Ivan,101

  `period` and `transaction` start at 1. Fields that contain a comma, a quote or
  a line break are quoted, as in RFC 4180.
  """

  @header "period,transaction,buyer,seller,price"

  @type transaction() :: %{buyer: String.t(), seller: String.t(), price: number()}

  @doc """
  Build the file content from the transactions of each period, as returned in
  the market's result info: `[{period_index, [transaction]}]`, where
  `period_index` starts at 0.
  """
  @spec encode([{non_neg_integer(), [transaction()]}]) :: String.t()
  def encode(transactions_per_period) when is_list(transactions_per_period) do
    lines =
      for {period_index, transactions} <- transactions_per_period,
          {transaction, n} <- Enum.with_index(transactions, 1) do
        [period_index + 1, n, transaction.buyer, transaction.seller, transaction.price]
        |> Enum.map_join(",", &escape/1)
      end

    Enum.join([@header | lines], "\n") <> "\n"
  end

  # Format one CSV field: whole floats as integers, and strings quoted when
  # they contain a comma, a quote or a line break.
  @spec escape(number() | String.t()) :: String.t()
  defp escape(value) when is_float(value) and value == trunc(value),
    do: Integer.to_string(trunc(value))

  defp escape(value) when is_number(value), do: to_string(value)

  defp escape(value) when is_binary(value) do
    if String.contains?(value, [",", "\"", "\n", "\r"]) do
      "\"" <> String.replace(value, "\"", "\"\"") <> "\""
    else
      value
    end
  end
end

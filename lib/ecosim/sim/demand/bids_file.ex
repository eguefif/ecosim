defmodule Ecosim.Sim.Demand.BidsFile do
  @moduledoc """
  Writes the bids of a demand simulation as a CSV file, one bid per line.

      item,participant,price
      Coffee,Alice,3
      Coffee,Bruno,2.5
      Book,Alice,12

  Items are in the order they were shown, and participants in alphabetical
  order within an item. Fields that contain a comma, a quote or a line break
  are quoted, as in RFC 4180.
  """

  @header "item,participant,price"

  @type item() :: %{name: String.t(), bids: %{String.t() => number()}}

  @doc """
  Build the file content from the items of the simulation's result info
  (see `t:Ecosim.Sim.Demand.result_info/0`).
  """
  @spec encode([item()]) :: String.t()
  def encode(items) when is_list(items) do
    lines =
      for item <- items, {participant, price} <- Enum.sort(item.bids) do
        Enum.map_join([item.name, participant, price], ",", &escape/1)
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

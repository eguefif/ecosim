defmodule EcosimWeb.SimLive.DemandLive.Price do
  @moduledoc """
  Parse and format the prices of the demand simulation.
  """

  @doc """
  Parse a price typed by a user. A comma is accepted as the decimal separator,
  and a whole number is returned as an integer.

      iex> EcosimWeb.SimLive.DemandLive.Price.parse(" 3,50 ")
      {:ok, 3.5}
      iex> EcosimWeb.SimLive.DemandLive.Price.parse("4.0")
      {:ok, 4}
      iex> EcosimWeb.SimLive.DemandLive.Price.parse("-1")
      :error
  """
  @spec parse(String.t()) :: {:ok, number()} | :error
  def parse(input) when is_binary(input) do
    case input |> String.trim() |> String.replace(",", ".") |> Float.parse() do
      {price, ""} when price >= 0 -> {:ok, normalize(price)}
      _ -> :error
    end
  end

  def parse(_), do: :error

  @doc """
  Format a price for display, with at most two decimals.

      iex> EcosimWeb.SimLive.DemandLive.Price.format(10 / 3)
      "3.33"
      iex> EcosimWeb.SimLive.DemandLive.Price.format(4.0)
      "4"
  """
  @spec format(number() | nil) :: String.t()
  def format(nil), do: "—"
  def format(price) when is_integer(price), do: Integer.to_string(price)

  def format(price) when is_float(price),
    do: price |> Float.round(2) |> normalize() |> to_string()

  defp normalize(price) when price == trunc(price), do: trunc(price)
  defp normalize(price), do: price
end

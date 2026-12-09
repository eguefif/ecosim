defmodule Ecosim.Sim.Demand.SetupFile do
  @moduledoc """
  Reads and writes the setup of a demand simulation (its items and budgets)
  as a JSON file, so a teacher can save it and load it in a later session.

      {
        "simulation": "demand",
        "version": 1,
        "items": ["Coffee", "Book"],
        "default_budget": 50,
        "budgets": {"Alice": 80}
      }

  `budgets` holds only the participants whose budget differs from
  `default_budget`.
  """

  alias Ecosim.Sim.Demand

  @simulation "demand"
  @version 1

  @type error() ::
          :invalid_json | :wrong_simulation | :no_items | :invalid_items | :invalid_budget

  @doc """
  Build the file content from a setup (see `Ecosim.Sim.Demand.setup/1`).
  """
  @spec encode(Demand.setup()) :: String.t()
  def encode(%{items: items, default_budget: default_budget, budgets: budgets}) do
    Jason.encode_to_iodata!(
      Jason.OrderedObject.new(
        simulation: @simulation,
        version: @version,
        items: items,
        default_budget: default_budget,
        budgets: budgets
      ),
      pretty: true
    )
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end

  @doc """
  Read a setup from the file content. A missing `default_budget` is
  `Ecosim.Sim.Demand.default_budget/0`, and missing `budgets` are empty.

  Duplicate item names are checked when the setup is loaded in the
  simulation, like items added one by one.
  """
  @spec decode(String.t()) :: {:ok, Demand.setup()} | {:error, error()}
  def decode(content) when is_binary(content) do
    with {:ok, %{} = data} <- decode_json(content),
         :ok <- check_simulation(data),
         {:ok, items} <- items(data),
         {:ok, default_budget} <- budget(Map.get(data, "default_budget", Demand.default_budget())),
         {:ok, budgets} <- budgets(Map.get(data, "budgets", %{})) do
      {:ok, %{items: items, default_budget: default_budget, budgets: budgets}}
    end
  end

  defp decode_json(content) do
    case Jason.decode(content) do
      {:ok, %{} = data} -> {:ok, data}
      _ -> {:error, :invalid_json}
    end
  end

  defp check_simulation(%{"simulation" => @simulation}), do: :ok
  defp check_simulation(_data), do: {:error, :wrong_simulation}

  defp items(%{"items" => []}), do: {:error, :no_items}

  defp items(%{"items" => items}) when is_list(items) do
    if Enum.all?(items, &is_binary/1), do: {:ok, items}, else: {:error, :invalid_items}
  end

  defp items(_data), do: {:error, :invalid_items}

  defp budget(budget) when is_number(budget) and budget >= 0, do: {:ok, budget}
  defp budget(_budget), do: {:error, :invalid_budget}

  defp budgets(budgets) when is_map(budgets) do
    if Enum.all?(Map.values(budgets), &match?({:ok, _}, budget(&1))),
      do: {:ok, budgets},
      else: {:error, :invalid_budget}
  end

  defp budgets(_budgets), do: {:error, :invalid_budget}
end

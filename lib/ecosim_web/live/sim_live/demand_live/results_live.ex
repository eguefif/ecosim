defmodule EcosimWeb.SimLive.DemandLive.ResultsLive do
  @moduledoc """
  Result step of the demand simulation: one demand curve per item,
  the raw bids with each item's demand schedule, and a CSV download of the bids.

  The parent LiveView must handle the `click-tab` and `restart-sim` events.
  """

  use EcosimWeb, :html

  alias Ecosim.Sim.Demand
  alias Ecosim.Sim.Demand.BidsFile
  alias EcosimWeb.ChartsLive.LineChartLive
  alias EcosimWeb.SimLive.DemandLive.Price

  attr :info, :map, required: true, doc: "the demand simulation's result info"
  attr :result_tab, :atom, required: true, doc: ":graphs or :raw"

  def result(assigns) do
    ~H"""
    <div id="demand-results" class="flex flex-col gap-4">
      <div class="flex flex-wrap justify-end gap-2">
        <a
          id="download-bids"
          href={"data:text/csv;charset=utf-8;base64," <> Base.encode64(BidsFile.encode(@info.items))}
          download="demand-bids.csv"
          class="btn btn-secondary btn-sm transition hover:-translate-y-0.5"
        >
          <.icon name="hero-arrow-down-tray" class="size-4" />
          {gettext("Download CSV")}
        </a>
        <button
          id="restart-sim"
          class="btn btn-warning btn-sm transition hover:-translate-y-0.5"
          phx-click="restart-sim"
          data-confirm={gettext("Remove every bid and start again from the first item?")}
        >
          <.icon name="hero-arrow-path" class="size-4" />
          {gettext("Run again")}
        </button>
      </div>

      <div class="tabs tabs-lift">
        <input
          type="radio"
          name="demand_result_tab"
          class="tab grow sm:grow-0"
          aria-label={gettext("Graphs")}
          phx-click="click-tab"
          phx-value-tab="graphs"
          checked={@result_tab == :graphs && "checked"}
        />
        <div class="tab-content bg-base-100 border-base-300 p-3 sm:p-6">
          <.graphs info={@info} />
        </div>

        <input
          type="radio"
          name="demand_result_tab"
          class="tab grow sm:grow-0"
          aria-label={gettext("Raw data")}
          phx-click="click-tab"
          phx-value-tab="raw"
          checked={@result_tab == :raw && "checked"}
        />
        <div class="tab-content bg-base-100 border-base-300 p-3 sm:p-6">
          <.raw_data info={@info} />
        </div>
      </div>
    </div>
    """
  end

  attr :info, :map, required: true

  def graphs(assigns) do
    ~H"""
    <div id="result-graphs">
      <div class="flex flex-wrap gap-6 sm:gap-8">
        <div
          :for={item <- @info.items}
          id={"demand-graph-#{item.id}"}
          class="flex min-w-0 grow basis-[24rem] flex-col gap-2"
        >
          <LineChartLive.plot_line
            :if={item.curve != []}
            id={"demand-chart-#{item.id}"}
            title={item.name}
            labels={[gettext("Demand")]}
            values={[item.line]}
            step_values={[item.curve]}
            display={:steps}
            display_toggle
            x_title={gettext("Quantity")}
            y_title={gettext("Price")}
          />
          <div
            :if={item.curve == []}
            id={"demand-chart-#{item.id}-empty"}
            class="flex h-full min-h-[12rem] flex-col items-center justify-center gap-1 rounded-box border-2 border-dashed border-base-300 text-sm"
          >
            <span class="font-semibold">{item.name}</span>
            <span class="opacity-60">{gettext("No bids")}</span>
          </div>
        </div>
      </div>
    </div>
    """
  end

  attr :info, :map, required: true

  def raw_data(assigns) do
    assigns = assign(assigns, :bidders, bidders(assigns.info.items))

    ~H"""
    <div id="raw-data" class="flex flex-col gap-8">
      <section class="flex flex-col gap-2">
        <h3 class="font-semibold">{gettext("Bids")}</h3>
        <div class="overflow-x-auto rounded-box border border-base-300">
          <table id="raw-bids-table" class="table table-sm table-zebra">
            <thead>
              <tr>
                <th>{gettext("Participant")}</th>
                <th :for={item <- @info.items} class="text-right">{item.name}</th>
                <th class="text-right">{gettext("Total")}</th>
                <th class="text-right">{gettext("Budget")}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={name <- @bidders} class="hover">
                <td>{name}</td>
                <td :for={item <- @info.items} class="text-right tabular-nums">
                  {item.bids |> Map.get(name) |> Price.format()}
                </td>
                <td class="text-right font-medium tabular-nums">
                  {@info.spent |> Map.get(name, 0) |> Price.format()}
                </td>
                <td class="text-right tabular-nums opacity-70">
                  {@info |> Demand.budget(name) |> Price.format()}
                </td>
              </tr>
            </tbody>
            <tfoot>
              <tr :for={{label, key} <- stats_rows()}>
                <th>{label}</th>
                <td :for={item <- @info.items} class="text-right font-medium tabular-nums">
                  {stat(item.stats, key)}
                </td>
                <td></td>
                <td></td>
              </tr>
            </tfoot>
          </table>
        </div>
      </section>

      <section class="flex flex-col gap-2">
        <h3 class="font-semibold">{gettext("Demand schedules")}</h3>
        <p class="text-sm opacity-70">
          {gettext("For each price, the number of participants willing to pay at least that price.")}
        </p>
        <div class="flex flex-wrap gap-4">
          <div
            :for={item <- @info.items}
            class="min-w-[12rem] grow basis-[12rem] overflow-x-auto rounded-box border border-base-300"
          >
            <table id={"schedule-#{item.id}"} class="table table-sm">
              <caption class="p-2 text-left font-semibold">{item.name}</caption>
              <thead>
                <tr>
                  <th class="text-right">{gettext("Price")}</th>
                  <th class="text-right">{gettext("Quantity")}</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={line <- item.schedule} class="hover">
                  <td class="text-right tabular-nums">{Price.format(line.price)}</td>
                  <td class="text-right tabular-nums">{line.quantity}</td>
                </tr>
                <tr :if={item.schedule == []}>
                  <td colspan="2" class="text-center opacity-60">{gettext("No bids")}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </section>
    </div>
    """
  end

  # Everyone who bid on at least one item, including participants who left.
  defp bidders(items) do
    items |> Enum.flat_map(&Map.keys(&1.bids)) |> Enum.uniq() |> Enum.sort()
  end

  defp stats_rows do
    [
      {gettext("Bids"), :count},
      {gettext("Average"), :mean},
      {gettext("Min"), :min},
      {gettext("Max"), :max}
    ]
  end

  defp stat(nil, :count), do: "0"
  defp stat(nil, _key), do: "—"
  defp stat(stats, :count), do: Integer.to_string(stats.count)
  defp stat(stats, key), do: stats |> Map.fetch!(key) |> Price.format()
end

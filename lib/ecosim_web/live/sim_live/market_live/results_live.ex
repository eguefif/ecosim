defmodule EcosimWeb.SimLive.MarketLive.ResultsLive do
  use EcosimWeb, :live_view

  alias Ecosim.Sim.Market.TransactionsFile
  alias EcosimWeb.ChartsLive.LineChartLive

  attr :info, :map, default: nil
  attr :result_tab, :atom
  attr :raw_tab, :atom, default: :periods

  def result(assigns) do
    ~H"""
    <div id="market-results" class="tabs tabs-lift">
      <input
        type="radio"
        name="my_market_result_tab"
        class="tab grow sm:grow-0"
        aria-label={gettext("Raw data")}
        phx-click="click-tab"
        phx-value-tab="raw"
        checked={@result_tab == :raw && "checked"}
      />
      <div class="tab-content bg-base-100 border-base-300 p-3 sm:p-6">
        <.raw_data info={@info} raw_tab={@raw_tab} />
      </div>

      <input
        type="radio"
        name="my_market_result_tab"
        class="tab grow sm:grow-0"
        aria-label={gettext("Graphs")}
        phx-click="click-tab"
        phx-value-tab="graphs"
        checked={@result_tab == :graphs && "checked"}
      />
      <div class="tab-content bg-base-100 border-base-300 p-3 sm:p-6">
        <.graphs info={@info} />
      </div>
    </div>
    """
  end

  attr :info, :map
  attr :raw_tab, :atom

  def raw_data(assigns) do
    ~H"""
    <div id="raw-data" class="flex flex-col gap-4">
      <div class="flex flex-wrap items-center justify-between gap-2">
        <div role="tablist" class="tabs tabs-box tabs-sm w-full sm:w-auto">
          <button
            id="raw-tab-periods"
            role="tab"
            class={["tab grow sm:grow-0", @raw_tab == :periods && "tab-active"]}
            phx-click="click-raw-tab"
            phx-value-tab="periods"
          >
            {gettext("Periods")}
          </button>
          <button
            id="raw-tab-transactions"
            role="tab"
            class={["tab grow sm:grow-0", @raw_tab == :transactions && "tab-active"]}
            phx-click="click-raw-tab"
            phx-value-tab="transactions"
          >
            {gettext("Transactions")}
          </button>
        </div>

        <a
          id="download-transactions"
          href={
            "data:text/csv;charset=utf-8;base64," <>
              Base.encode64(TransactionsFile.encode(@info.transactions))
          }
          download="market-transactions.csv"
          class="btn btn-secondary btn-sm w-full transition hover:-translate-y-0.5 sm:w-auto"
        >
          <.icon name="hero-arrow-down-tray" class="size-4" />
          {gettext("Download CSV")}
        </a>
      </div>

      <div class="overflow-x-auto rounded-box border border-base-300">
        <%= if @raw_tab == :periods do %>
          <table id="raw-data-periods" class="table table-sm table-zebra">
            <thead>
              <tr>
                <th>{gettext("Period")}</th>
                <th class="text-right">{gettext("Transactions")}</th>
                <th class="text-right">{gettext("Average price")}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={{index, transactions} <- @info.transactions} class="hover">
                <td>{index + 1}</td>
                <td class="text-right tabular-nums">{length(transactions)}</td>
                <td class="text-right font-medium tabular-nums">{average_price(transactions)}</td>
              </tr>
            </tbody>
          </table>
        <% else %>
          <table id="raw-data-transactions" class="table table-sm table-zebra">
            <thead>
              <tr>
                <th>{gettext("Period")}</th>
                <th>{gettext("Transaction")}</th>
                <th class="text-right">{gettext("Price")}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={row <- transaction_rows(@info.transactions)} class="hover">
                <td>{row.period}</td>
                <td class="tabular-nums">{row.number}</td>
                <td class="text-right font-medium tabular-nums">{format_number(row.price)}</td>
              </tr>
            </tbody>
          </table>
        <% end %>
      </div>
    </div>
    """
  end

  # One row per transaction, numbered across all periods like the "price per
  # transaction" graph.
  defp transaction_rows(transactions_per_period) do
    for({index, transactions} <- transactions_per_period, transaction <- transactions) do
      %{period: index + 1, price: transaction.price}
    end
    |> Enum.with_index(1)
    |> Enum.map(fn {row, number} -> Map.put(row, :number, number) end)
  end

  defp average_price([]), do: "—"

  defp average_price(transactions) do
    prices = Enum.map(transactions, & &1.price)
    (Enum.sum(prices) / length(prices)) |> Float.round(2) |> format_number()
  end

  # 100.0 -> "100", 100.25 -> "100.25"
  defp format_number(number) when is_float(number) and number == trunc(number),
    do: Integer.to_string(trunc(number))

  defp format_number(number), do: to_string(number)

  attr :info, :map

  def graphs(assigns) do
    ~H"""
    <div id="result-graphs" class="flex flex-col gap-6 sm:gap-8">
      <div class="text-lg font-bold">{gettext("Results")}</div>
      <%!-- Each chart is at least 32rem wide (or the full width on small screens)
           and the charts wrap to the next line when they do not fit. --%>
      <div class="flex flex-wrap gap-6 sm:gap-8">
        <div class="min-w-0 grow basis-[32rem]">
          <LineChartLive.plot_line
            id="market-chart"
            title={gettext("Market Graph")}
            labels={[gettext("buyer"), gettext("seller")]}
            values={@info.market_plot}
          />
        </div>

        <div class="min-w-0 grow basis-[32rem]">
          <LineChartLive.plot_line
            id="price-per-transaction-chart"
            title={gettext("Experience result 1")}
            labels={[gettext("Transactions")]}
            values={[@info.price_per_transaction_plot]}
          />
        </div>

        <div class="min-w-0 grow basis-[32rem]">
          <LineChartLive.plot_line
            id="transactions-per-period-chart"
            title={gettext("Experience result 2")}
            labels={[gettext("Transactions per period")]}
            values={[@info.transactions_per_period_plot]}
          />
        </div>
      </div>
    </div>
    """
  end
end

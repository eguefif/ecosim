defmodule EcosimWeb.SimLive.MarketLive.ResultsLive do
  use EcosimWeb, :live_view

  alias Ecosim.Sim.Market.TransactionsFile
  alias EcosimWeb.ChartsLive.LineChartLive

  attr :info, :map, default: nil
  attr :result_tab, :atom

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
        <.raw_data info={@info} />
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

  def raw_data(assigns) do
    ~H"""
    <div id="raw-data" class="flex flex-col gap-2">
      <div class="flex flex-wrap items-center justify-between gap-2 pb-2">
        <p class="text-sm text-base-content/70">
          {ngettext("1 period", "%{count} periods", length(@info.transactions))} · {ngettext(
            "1 transaction",
            "%{count} transactions",
            total_transactions(@info.transactions)
          )}
        </p>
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

      <%!-- Column headers for the period rows, only on wide screens. On a phone
           each period row shows its own labels instead. --%>
      <div class="hidden grid-cols-4 px-4 pr-12 text-xs font-semibold uppercase tracking-wide text-base-content/60 sm:grid">
        <span>{gettext("Period")}</span>
        <span class="text-right">{gettext("Transactions")}</span>
        <span class="text-right">{gettext("Average price")}</span>
        <span class="text-right">{gettext("Price range")}</span>
      </div>

      <%!-- First level: one row per period, with a summary --%>
      <div
        :for={{index, transactions} <- @info.transactions}
        id={"raw-data-period-#{index}"}
        class="collapse collapse-arrow bg-base-200 border border-base-300 transition-colors hover:border-primary/40"
      >
        <input type="checkbox" checked aria-label={gettext("Period %{n}", n: index + 1)} />
        <div class="collapse-title flex flex-col gap-1 py-3 pr-10 pl-3 text-sm sm:grid sm:grid-cols-4 sm:items-center sm:gap-0 sm:px-4 sm:pr-12">
          <span class="flex items-center gap-2 font-semibold">
            {gettext("Period %{n}", n: index + 1)}
            <span class="badge badge-sm badge-primary badge-soft tabular-nums sm:hidden">
              {ngettext("1 transaction", "%{count} transactions", length(transactions))}
            </span>
          </span>
          <span class="hidden text-right tabular-nums sm:block">
            <span class="badge badge-sm badge-primary badge-soft">{length(transactions)}</span>
          </span>
          <span class="text-xs text-base-content/70 tabular-nums sm:text-right sm:text-sm sm:text-base-content">
            <span class="sm:hidden">{gettext("Average price")}: </span>{average_price(transactions)}
          </span>
          <span class="text-xs text-base-content/70 tabular-nums sm:text-right sm:text-sm sm:text-base-content">
            <span class="sm:hidden">{gettext("Price range")}: </span>{price_range(transactions)}
          </span>
        </div>

        <%!-- Second level: the transactions of the period --%>
        <div class="collapse-content px-2 sm:px-4">
          <%= if transactions == [] do %>
            <p class="py-2 text-sm text-base-content/60">{gettext("No transactions")}</p>
          <% else %>
            <div class="overflow-x-auto rounded-box">
              <table
                id={"raw-data-period-#{index}-transactions"}
                class="table table-sm table-zebra bg-base-100"
              >
                <thead>
                  <tr>
                    <th class="w-8 px-2 sm:w-12 sm:px-3">#</th>
                    <th class="px-2 sm:px-3">{gettext("Buyer")}</th>
                    <th class="px-2 sm:px-3">{gettext("Seller")}</th>
                    <th class="px-2 text-right sm:px-3">{gettext("Price")}</th>
                  </tr>
                </thead>
                <tbody>
                  <tr :for={{transaction, n} <- Enum.with_index(transactions, 1)} class="hover">
                    <td class="px-2 text-base-content/50 tabular-nums sm:px-3">{n}</td>
                    <td class="px-2 break-words sm:px-3">{transaction.buyer}</td>
                    <td class="px-2 break-words sm:px-3">{transaction.seller}</td>
                    <td class="px-2 text-right font-medium tabular-nums sm:px-3">
                      {transaction.price}
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  defp total_transactions(transactions_per_period) do
    Enum.reduce(transactions_per_period, 0, fn {_index, transactions}, acc ->
      acc + length(transactions)
    end)
  end

  defp average_price([]), do: "—"

  defp average_price(transactions) do
    prices = Enum.map(transactions, & &1.price)
    (Enum.sum(prices) / length(prices)) |> Float.round(2) |> format_number()
  end

  defp price_range([]), do: "—"

  defp price_range(transactions) do
    {min, max} = transactions |> Enum.map(& &1.price) |> Enum.min_max()
    if min == max, do: format_number(min), else: "#{format_number(min)} – #{format_number(max)}"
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

defmodule EcosimWeb.ChartsLive.LineChartLive do
  use EcosimWeb, :live_view

  attr :id, :string, required: true, doc: "DOM id of the chart's canvas"
  attr :title, :string, required: true
  attr :labels, :list, required: true
  attr :values, :list, doc: "[[x1, y1], [x2, y2]...]"

  def plot_line(assigns) do
    ~H"""
    <%!-- The width must not depend on the canvas: when the chart is mounted
         hidden (e.g. in an inactive tab), Chart.js sizes the canvas to 0 and
         would never grow back once shown. --%>
    <figure class="flex w-full min-w-0 flex-col gap-2">
      <figcaption class="text-sm font-semibold text-base-content/80">{@title}</figcaption>
      <div class="relative h-[240px] w-full min-w-0 sm:h-[300px]">
        <canvas
          id={@id}
          phx-hook=".LineChart"
          phx-update="ignore"
          data-chart={Jason.encode!(%{title: @title, labels: @labels, values: @values})}
        ></canvas>
      </div>
    </figure>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".LineChart">
        import Chart from "chart.js/auto"

        export default {
          mounted() {
            const {labels, values} = JSON.parse(this.el.dataset.chart)

            const datasets = labels.map((label, i) => ({
              label: label,
              data: values[i] || [],
              borderWidth: 1
            }))

            // Fit the x axis to the data (e.g. 1..12 transactions) instead of
            // a rounded range like 0..15.
            const xs = values.flat().map(point => point.x)

            this.chart = new Chart(this.el, {
              type: "line",
              data: {
                datasets: datasets,
              },
              options: {
                maintainAspectRatio: false,
                plugins: {
                  legend: {
                    labels: {boxWidth: 12, boxHeight: 12}
                  }
                },
                scales: {
                  x: {
                    type: "linear",
                    min: xs.length ? Math.min(...xs) : undefined,
                    max: xs.length ? Math.max(...xs) : undefined,
                    ticks: {precision: 0}
                  }
                }
              }
            })
          },
        destroyed() {
          this.chart.destroy()
        }
      }
    </script>
    """
  end
end

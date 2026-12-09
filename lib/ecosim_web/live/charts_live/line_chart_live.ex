defmodule EcosimWeb.ChartsLive.LineChartLive do
  use EcosimWeb, :live_view

  attr :id, :string, required: true, doc: "DOM id of the chart"
  attr :title, :string, required: true
  attr :labels, :list, required: true
  attr :values, :list, doc: "one list of points per label: [[%{x: x, y: y}, ...], ...]"

  attr :display, :atom,
    default: :line,
    values: [:line, :steps],
    doc: "the display shown first: a continuous line or steps"

  attr :display_toggle, :boolean,
    default: false,
    doc: "show a toggle to switch between the line and steps displays"

  attr :step_values, :list,
    default: nil,
    doc: "the points of the steps display, like `values`. Defaults to `values`"

  attr :step_position, :string,
    default: "before",
    values: ["before", "after", "middle"],
    doc: "Chart.js `stepped` option used by the steps display"

  attr :x_title, :string, default: nil, doc: "title of the x axis"
  attr :y_title, :string, default: nil, doc: "title of the y axis"

  def plot_line(assigns) do
    assigns =
      assigns
      |> assign(:step_values, assigns.step_values || assigns.values)
      |> assign(:displays, line: gettext("Line"), steps: gettext("Steps"))

    ~H"""
    <%!-- The width must not depend on the canvas: when the chart is mounted
         hidden (e.g. in an inactive tab), Chart.js sizes the canvas to 0 and
         would never grow back once shown.

         The hook owns the whole figure (phx-update="ignore"): the toggle
         switches the display in the browser, without a server round trip. --%>
    <figure
      id={@id}
      phx-hook=".LineChart"
      phx-update="ignore"
      class="flex w-full min-w-0 flex-col gap-2"
      data-chart={
        Jason.encode!(%{
          labels: @labels,
          values: @values,
          step_values: @step_values,
          step_position: @step_position,
          display: @display,
          x_title: @x_title,
          y_title: @y_title
        })
      }
    >
      <div class="flex flex-wrap items-center justify-between gap-2">
        <figcaption class="text-sm font-semibold text-base-content/80">{@title}</figcaption>
        <div :if={@display_toggle} role="tablist" class="tabs tabs-box tabs-xs">
          <button
            :for={{display, label} <- @displays}
            id={"#{@id}-display-#{display}"}
            type="button"
            role="tab"
            data-display={display}
            aria-selected={to_string(display == @display)}
            class={["tab transition-colors", display == @display && "tab-active"]}
          >
            {label}
          </button>
        </div>
      </div>
      <div class="relative h-[240px] w-full min-w-0 sm:h-[300px]">
        <canvas></canvas>
      </div>
    </figure>

    <script :type={Phoenix.LiveView.ColocatedHook} name=".LineChart">
      import Chart from "chart.js/auto"

      export default {
        mounted() {
          this.config = JSON.parse(this.el.dataset.chart)
          const {labels, values, step_values, display, x_title, y_title} = this.config

          // Fit the x axis to the data (e.g. 1..12 transactions) instead of
          // a rounded range like 0..15. Both displays share the axis, so it
          // does not move when switching.
          const xs = values.concat(step_values).flat().map(point => point.x)

          this.chart = new Chart(this.el.querySelector("canvas"), {
            type: "line",
            data: {
              datasets: labels.map(label => ({label: label}))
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
                  ticks: {precision: 0},
                  title: {display: !!x_title, text: x_title}
                },
                y: {
                  title: {display: !!y_title, text: y_title}
                }
              }
            }
          })

          this.el.querySelectorAll("[data-display]").forEach(button => {
            button.addEventListener("click", () => this.show(button.dataset.display))
          })

          this.show(display)
        },

        show(display) {
          const steps = display === "steps"
          const values = steps ? this.config.step_values : this.config.values

          this.chart.data.datasets.forEach((dataset, i) => {
            dataset.data = values[i] || []
            dataset.stepped = steps ? this.config.step_position : false
            dataset.borderWidth = steps ? 2 : 1
          })
          this.chart.update()

          this.el.querySelectorAll("[data-display]").forEach(button => {
            const active = button.dataset.display === display
            button.classList.toggle("tab-active", active)
            button.setAttribute("aria-selected", active)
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

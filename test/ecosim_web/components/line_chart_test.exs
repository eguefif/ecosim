defmodule EcosimWeb.ChartsLive.LineChartLiveTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias EcosimWeb.ChartsLive.LineChartLive

  @points [[%{x: 1, y: 10}, %{x: 3, y: 5}]]

  defp render_chart(attrs) do
    (&LineChartLive.plot_line/1)
    |> render_component(Map.merge(%{id: "chart", title: "Demand", labels: ["A"]}, attrs))
    |> LazyHTML.from_fragment()
  end

  defp chart_data(document) do
    [data] = document |> LazyHTML.query("#chart") |> LazyHTML.attribute("data-chart")
    Jason.decode!(data)
  end

  test "shows a line without a toggle by default" do
    document = render_chart(%{values: @points})

    assert %{"display" => "line", "step_values" => step_values} = chart_data(document)
    assert step_values == chart_data(document)["values"]
    assert document |> LazyHTML.query("[data-display]") |> Enum.empty?()
  end

  test "the toggle starts on the chosen display, with its own step values" do
    step_points = [[%{x: 0, y: 10}, %{x: 1, y: 10}, %{x: 3, y: 5}]]

    document =
      render_chart(%{
        values: @points,
        step_values: step_points,
        display: :steps,
        display_toggle: true
      })

    assert %{"display" => "steps", "step_position" => "before"} = chart_data(document)
    assert chart_data(document)["step_values"] |> hd() |> length() == 3

    assert document |> LazyHTML.query("#chart-display-steps.tab-active") |> Enum.count() == 1
    assert document |> LazyHTML.query("#chart-display-line:not(.tab-active)") |> Enum.count() == 1
  end
end

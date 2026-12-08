defmodule EcosimWeb.SimLive.DemandLive do
  @moduledoc """
  The teacher's LiveView of a demand simulation (`Ecosim.Sim.Demand`).

  It owns the simulation: the `Ecosim.Sim.SimServer` stops when this LiveView
  stops. Participants join with `EcosimWeb.SimLive.DemandLive.JoinDemandSimLive`.
  """

  use EcosimWeb, :live_view

  alias Ecosim.Sim.SimServer
  alias EcosimWeb.SimLog
  alias EcosimWeb.SimLive.DemandLive.Price
  alias EcosimWeb.SimLive.DemandLive.PreparationLive, as: Preparation
  alias EcosimWeb.SimLive.DemandLive.ResultsLive, as: Results
  alias EcosimWeb.SimLive.DemandLive.SimLive, as: Sim

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} lock_locale>
      <.header>
        {gettext("Demand curve")}
        <span :if={@mode} class="font-normal opacity-60">({mode_label(@mode)})</span>
        <:subtitle>
          {gettext("Each participant gives the maximum price they are willing to pay for each item.")}
        </:subtitle>
        <:actions>
          <button
            :if={@info.step != :preparation}
            id="back-btn"
            phx-click="back"
            class="btn btn-ghost"
          >
            <.icon name="hero-arrow-left" class="size-5" />
            {gettext("Back")}
          </button>
        </:actions>
      </.header>

      <Preparation.preparation
        :if={@info.step == :preparation}
        info={@info}
        item_form={@item_form}
        join_code={@sim_id}
        mode={@mode}
      />

      <Sim.sim :if={@info.step == :sim} info={@info} mode={@mode} />

      <Results.result
        :if={@info.step == :result}
        info={@info}
        result_tab={@result_tab}
        chart_styles={@chart_styles}
      />
    </Layouts.app>
    """
  end

  defp mode_label(:one_for_all), do: gettext("One user for all")
  defp mode_label(:bot), do: gettext("One user with bots")
  defp mode_label(:multi), do: gettext("Multi-user")

  @impl true
  def mount(%{"sim_id" => sim_id}, _session, socket) do
    sim_id = String.to_integer(sim_id)
    if connected?(socket), do: SimServer.monitor_simulation_liveview(sim_id)

    {:ok,
     socket
     |> assign(:client_info, SimLog.client_info(socket))
     |> assign(:sim_id, sim_id)
     |> assign(:mode, SimServer.mode(sim_id))
     |> assign(:info, SimServer.info(sim_id))
     |> assign(:result_tab, :graphs)
     |> assign(:chart_styles, %{})
     |> assign_item_form(%{"name" => ""})}
  end

  defp assign_item_form(socket, params, errors \\ []) do
    assign(socket, :item_form, to_form(params, as: :item, errors: errors))
  end

  # Preparation events ****************************************************

  @impl true
  def handle_event("validate-item", %{"item" => params}, socket) do
    {:noreply, assign_item_form(socket, params)}
  end

  def handle_event("add-item", %{"item" => %{"name" => name} = params}, socket) do
    case SimServer.update(socket.assigns.sim_id, :add_item, %{name: name}) do
      {:ok, info} ->
        {:noreply, socket |> assign(:info, info) |> assign_item_form(%{"name" => ""})}

      {:error, reason} ->
        {:noreply, assign_item_form(socket, params, name: {error_message(reason), []})}
    end
  end

  def handle_event("remove-item", %{"id" => id}, socket) do
    update_sim(socket, :remove_item, %{item_id: String.to_integer(id)})
  end

  def handle_event("start", _params, socket), do: update_sim(socket, :step_forward)

  def handle_event("back", _params, socket), do: update_sim(socket, :step_back)

  # Sim events ************************************************************

  def handle_event("previous-item", _params, socket), do: update_sim(socket, :previous_item)

  def handle_event("next-item", _params, socket), do: update_sim(socket, :next_item)

  def handle_event("show-results", _params, socket) do
    SimLog.log(:result_viewed, socket.assigns.client_info,
      sim: "demand",
      mode: socket.assigns.mode
    )

    update_sim(socket |> assign(:result_tab, :graphs), :step_forward)
  end

  # One-for-all mode: the teacher types a participant's price.
  def handle_event("teacher-bid", %{"participant" => name, "price" => price}, socket) do
    case Price.parse(price) do
      {:ok, price} -> update_sim(socket, :bid, %{participant: name, price: price})
      :error -> {:noreply, put_flash(socket, :error, error_message(:invalid_price))}
    end
  end

  # Result events *********************************************************

  def handle_event("restart-sim", _params, socket), do: update_sim(socket, :restart_sim)

  def handle_event("click-tab", %{"tab" => tab}, socket) when tab in ["graphs", "raw"] do
    {:noreply, assign(socket, :result_tab, String.to_existing_atom(tab))}
  end

  def handle_event("chart-style", %{"item" => item_id, "style" => style}, socket)
      when style in ["steps", "line"] do
    chart_styles =
      Map.put(
        socket.assigns.chart_styles,
        String.to_integer(item_id),
        String.to_existing_atom(style)
      )

    {:noreply, assign(socket, :chart_styles, chart_styles)}
  end

  defp update_sim(socket, command, params \\ %{}) do
    case SimServer.update(socket.assigns.sim_id, command, params) do
      {:ok, info} -> {:noreply, assign(socket, :info, info)}
      {:error, reason} -> {:noreply, put_flash(socket, :error, error_message(reason))}
    end
  end

  defp error_message(:empty_name), do: gettext("The item needs a name.")
  defp error_message(:duplicate_item), do: gettext("This item is already in the list.")
  defp error_message(:no_items), do: gettext("Add at least one item first.")
  defp error_message(:invalid_price), do: gettext("Enter a price of 0 or more.")
  defp error_message(_reason), do: gettext("This action is not possible now.")

  # handle_info ***********************************************************

  # Bids, and participants joining or leaving, change what is shown.
  @impl true
  def handle_info(message, socket)
      when message in [:update, :new_participants, :remove_participant] do
    {:noreply, assign(socket, :info, SimServer.info(socket.assigns.sim_id))}
  end
end

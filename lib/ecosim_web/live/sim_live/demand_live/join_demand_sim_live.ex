defmodule EcosimWeb.SimLive.DemandLive.JoinDemandSimLive do
  @moduledoc """
  A participant's LiveView of a demand simulation (`Ecosim.Sim.Demand`).

  The participant waits until the teacher starts, then gives the maximum price
  they are willing to pay for the item the teacher shows. They can change it
  until the teacher moves to the next item.
  """

  use EcosimWeb, :live_view

  alias Ecosim.Sim.Demand
  alias Ecosim.Sim.SimServer
  alias EcosimWeb.SimLive.DemandLive.Price
  alias Phoenix.LiveView.JS

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} lock_locale>
      <div class="mx-auto flex w-full max-w-md flex-col gap-6">
        <.header>
          {gettext("Demand curve")}
          <:subtitle>{@name}</:subtitle>
        </.header>

        <.waiting_screen :if={@status == :waiting} />
        <.bid_screen
          :if={@status == :running}
          info={@info}
          bid_form={@bid_form}
          my_bid={Map.get(@info.current_bids, @name)}
          budget={Demand.budget(@info, @name)}
          available={Demand.available_budget(@info, @name)}
        />
        <.message_screen :if={@status == :results} id="results-screen" icon="hero-chart-bar">
          {gettext("Thank you! The teacher is showing the demand curves.")}
        </.message_screen>
        <.message_screen :if={@status == :finished} id="finished-screen" icon="hero-check-circle">
          {gettext("The simulation is finished")}
        </.message_screen>
        <.message_screen
          :if={@status == :error}
          id="error-screen"
          icon="hero-exclamation-triangle"
        >
          {gettext("There is no simulation for this code")}
        </.message_screen>
      </div>
    </Layouts.app>
    """
  end

  defp waiting_screen(assigns) do
    ~H"""
    <div id="waiting-screen" class="card bg-base-200 shadow-md">
      <div class="card-body items-center gap-3 text-center">
        <span class="loading loading-dots loading-md"></span>
        {gettext("Waiting for the teacher to start...")}
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :icon, :string, required: true
  slot :inner_block, required: true

  defp message_screen(assigns) do
    ~H"""
    <div id={@id} class="card bg-base-200 shadow-md">
      <div class="card-body items-center gap-3 text-center">
        <.icon name={@icon} class="size-10 text-primary" />
        {render_slot(@inner_block)}
      </div>
    </div>
    """
  end

  attr :info, :map, required: true
  attr :bid_form, Phoenix.HTML.Form, required: true
  attr :my_bid, :any, required: true
  attr :budget, :any, required: true, doc: "the participant's budget"
  attr :available, :any, required: true, doc: "what the participant can bid on this item"

  defp bid_screen(assigns) do
    ~H"""
    <%!-- The id changes with the item, so the card is mounted again and slides in. --%>
    <section
      id={"bid-card-#{@info.current_item.id}"}
      class="card bg-base-100 shadow-md"
      phx-mounted={slide_in()}
    >
      <div class="card-body gap-4">
        <span id="item-position" class="text-xs font-semibold uppercase tracking-widest opacity-60">
          {gettext("Item %{position} / %{count}",
            position: @info.current_item_index + 1,
            count: @info.items_count
          )}
        </span>
        <h2 id="current-item" class="text-3xl font-bold">{@info.current_item.name}</h2>

        <div id="my-budget" class="grid grid-cols-2 gap-2 text-center">
          <div class="rounded-lg bg-base-200 p-2">
            <div class="text-xs opacity-60">{gettext("Your budget")}</div>
            <div class="text-xl font-bold tabular-nums">{Price.format(@budget)}</div>
          </div>
          <div class={[
            "rounded-lg p-2 transition-colors duration-300",
            if(@available > 0, do: "bg-primary/10", else: "bg-warning/20")
          ]}>
            <div class="text-xs opacity-60">{gettext("Available for this item")}</div>
            <div id="available-budget" class="text-xl font-bold tabular-nums">
              {Price.format(@available)}
            </div>
          </div>
        </div>
        <p class="text-sm opacity-70">
          {gettext("What is the maximum price you are willing to pay for it?")}
        </p>

        <.form for={@bid_form} id="bid-form" phx-submit="bid" class="flex items-start gap-2">
          <div class="grow">
            <.input
              field={@bid_form[:price]}
              type="text"
              inputmode="decimal"
              autocomplete="off"
              placeholder="0"
              class="input input-lg w-full tabular-nums"
            />
          </div>
          <button
            id="bid-submit"
            class="btn btn-primary btn-lg transition hover:-translate-y-0.5"
            phx-disable-with={gettext("Sending...")}
          >
            {if(@my_bid, do: gettext("Update"), else: gettext("Submit"))}
          </button>
        </.form>

        <div
          :if={@my_bid}
          id="my-bid"
          class="flex items-start gap-2 rounded-lg bg-success/15 p-3 text-sm"
          phx-mounted={JS.transition({"ease-out duration-300", "opacity-0", "opacity-100"})}
        >
          <.icon name="hero-check-circle" class="size-5 shrink-0 text-success" />
          <span>
            {gettext("Your price: %{price}. You can change it until the teacher moves on.",
              price: Price.format(@my_bid)
            )}
          </span>
        </div>
      </div>
    </section>
    """
  end

  defp slide_in do
    JS.transition(
      {"ease-out duration-300", "opacity-0 translate-x-8", "opacity-100 translate-x-0"},
      time: 300
    )
  end

  @impl true
  def mount(%{"sim_id" => sim_id, "name" => name}, _session, socket) do
    socket = assign(socket, name: name, item_id: nil, bid_form: to_form(%{}, as: :bid))

    with {sim_id, ""} <- Integer.parse(sim_id),
         :ok <- SimServer.simulation?(sim_id) do
      if connected?(socket), do: join_simulation(sim_id, name)

      {:ok, socket |> assign(:sim_id, sim_id) |> assign_info(SimServer.info(sim_id))}
    else
      _ -> {:ok, assign(socket, sim_id: nil, info: nil, status: :error)}
    end
  end

  # Only from the connected mount: the disconnected render runs in a short-lived
  # process whose :DOWN would remove the participant right after joining.
  # The participant is added again if missing, e.g. when the page is opened
  # directly from its URL or after a reload removed it.
  defp join_simulation(sim_id, name) do
    unless name in SimServer.sim_participants(sim_id) do
      :ok = SimServer.add_participant_to_simulation(sim_id, name)
    end

    SimServer.subscribe(sim_id)
    SimServer.monitor_participant_liveview(sim_id, name)
  end

  # Assign the info and its status. When the current item changes, the form
  # is reset with the participant's bid on the new item, if any. Otherwise it
  # is kept, so an update from another participant does not clear what is
  # being typed.
  defp assign_info(socket, info) do
    socket = assign(socket, info: info, status: step_to_status(info.step))

    case info do
      %{step: :sim, current_item: %{id: id}} when id != socket.assigns.item_id ->
        socket |> assign(:item_id, id) |> reset_bid_form()

      %{step: :sim} ->
        socket

      _ ->
        assign(socket, :item_id, nil)
    end
  end

  defp reset_bid_form(socket) do
    price =
      case Map.get(socket.assigns.info.current_bids, socket.assigns.name) do
        nil -> ""
        price -> Price.format(price)
      end

    assign(socket, :bid_form, to_form(%{"price" => price}, as: :bid))
  end

  defp step_to_status(:preparation), do: :waiting
  defp step_to_status(:sim), do: :running
  defp step_to_status(:result), do: :results

  @impl true
  def handle_event("bid", %{"bid" => %{"price" => input} = params}, socket) do
    %{sim_id: sim_id, name: name, item_id: item_id} = socket.assigns

    with {:ok, price} <- Price.parse(input),
         {:ok, info} <-
           SimServer.update(sim_id, :bid, %{participant: name, price: price, item_id: item_id}) do
      {:noreply, socket |> assign_info(info) |> reset_bid_form()}
    else
      :error ->
        errors = [price: {gettext("Enter a price of 0 or more."), []}]
        {:noreply, assign(socket, :bid_form, to_form(params, as: :bid, errors: errors))}

      {:error, :over_budget} ->
        info = SimServer.info(sim_id)

        message =
          gettext("That is more than you can spend on this item (%{available}).",
            available: info |> Demand.available_budget(name) |> Price.format()
          )

        {:noreply,
         socket
         |> assign_info(info)
         |> assign(:bid_form, to_form(params, as: :bid, errors: [price: {message, []}]))}

      {:error, :item_changed} ->
        {:noreply,
         socket
         |> assign_info(SimServer.info(sim_id))
         |> put_flash(:error, gettext("The teacher moved to the next item. Try again."))}

      {:error, _reason} ->
        {:noreply, assign_info(socket, SimServer.info(sim_id))}
    end
  end

  @impl true
  def handle_info(:update, socket) do
    {:noreply, assign_info(socket, SimServer.info(socket.assigns.sim_id))}
  end

  def handle_info(:simulation_finished, socket) do
    {:noreply, assign(socket, :status, :finished)}
  end

  def handle_info(message, socket) when message in [:new_participants, :remove_participant] do
    {:noreply, socket}
  end
end

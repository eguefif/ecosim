defmodule EcosimWeb.SimLive.MarketLive do
  use EcosimWeb, :live_view

  alias Ecosim.Sim.SimServer
  alias Ecosim.Sim.Market.Actor
  alias Ecosim.Sim.Market.ActorsFile

  alias EcosimWeb.SimLog
  alias EcosimWeb.SimLive.MarketLive.PreparationLive, as: Preparation
  alias EcosimWeb.SimLive.MarketLive.ResultsLive, as: Results
  alias EcosimWeb.SimLive.MarketLive.SimLive, as: Sim

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} lock_locale>
      <.market_header mode={@mode} />

      <Preparation.preparation
        :if={@info.step == :preparation}
        info={@info}
        uploads={@uploads}
      />

      <Sim.sim
        :if={@info.step == :sim}
        info={@info}
        offer_focus_actor_name={@offer_focus_actor_name}
      />

      <Results.result
        :if={@info.step == :result}
        info={@info}
        result_tab={@result_tab}
        raw_tab={@raw_tab}
      />
    </Layouts.app>
    """
  end

  attr :mode, :atom

  def market_header(assigns) do
    ~H"""
    <.header>
      {gettext("Market")} - ({get_mode(@mode)})
      <:subtitle>
        <.link navigate="https://www.researchgate.net/publication/24106520_An_Experimental_Study_of_Competitive_Market_Behavior">
          {gettext("Based on Vernon Smith's 1962 paper")}
        </.link>
      </:subtitle>
      <:actions>
        <button phx-click="back" class="btn btn-primary">
          <.icon name="hero-arrow-left" class="size-6" />
          {gettext("Back")}
        </button>
      </:actions>
    </.header>
    """
  end

  defp get_mode(:one_for_all), do: gettext("One user for all")
  defp get_mode(:bot), do: gettext("One user with bots")
  defp get_mode(:multi), do: gettext("Multi-user")

  @impl true
  def mount(%{"sim_id" => sim_id}, _session, socket) do
    sim_id = String.to_integer(sim_id)
    if connected?(socket), do: SimServer.monitor_simulation_liveview(sim_id)

    {:ok,
     socket
     |> assign(:client_info, SimLog.client_info(socket))
     |> assign(:sim_id, sim_id)
     |> assign(:result_tab, :raw)
     |> assign(:raw_tab, :periods)
     |> assign(:mode, SimServer.mode(sim_id))
     |> assign(:info, SimServer.info(sim_id))
     |> assign(:market_model, 1)
     |> assign(:offer_focus_actor_name, nil)
     |> allow_upload(:actors_file,
       accept: ~w(.csv .txt),
       max_entries: 1,
       max_file_size: 1_000_000
     )}
  end

  @impl true
  def handle_event("back", _, socket) do
    sim_id = socket.assigns.sim_id

    {:ok, info} =
      SimServer.update(sim_id, :step_back, %{})

    {:noreply, socket |> assign(:info, info)}
  end

  # Preparation Events ****************************************************

  def handle_event("validate_actors_upload", _params, socket), do: {:noreply, socket}

  def handle_event("cancel_actors_upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :actors_file, ref)}
  end

  def handle_event("save_actors_upload", _params, socket) do
    content =
      socket
      |> consume_uploaded_entries(:actors_file, fn %{path: path}, _entry ->
        {:ok, File.read!(path)}
      end)
      |> List.first()

    with content when is_binary(content) <- content,
         {:ok, actors} <- ActorsFile.decode(content),
         {:ok, info} <- SimServer.update(socket.assigns.sim_id, :set_actors, actors) do
      {:noreply,
       socket
       |> assign(:info, info)
       |> put_flash(:info, gettext("Actors updated from the file."))}
    else
      nil -> {:noreply, socket}
      {:error, reason} -> {:noreply, put_flash(socket, :error, actors_file_error(reason))}
    end
  end

  def handle_event("start", _, socket) do
    {:ok, info} = socket.assigns.sim_id |> SimServer.update(:step_forward)

    {:noreply, socket |> assign(:info, info)}
  end

  def handle_event("select-model", %{"model" => market_model}, socket) do
    market_model = String.to_integer(market_model)

    {:ok, info} =
      socket.assigns.sim_id
      |> SimServer.update(:select_model, %{market_model: market_model})

    {:noreply, socket |> assign(:info, info)}
  end

  # Simulation Events ***************************************************

  def handle_event("restart-sim", _, socket) do
    {:ok, info} = socket.assigns.sim_id |> SimServer.update(:restart_sim)
    {:noreply, assign(socket, :info, info) |> assign(:period_index, 0)}
  end

  def handle_event(
        "add-action",
        %{"actor" => action_actor_name, "price" => price},
        %{assigns: %{sim_id: sim_id}} = socket
      ) do
    price =
      case Integer.parse(price) do
        :error -> 0
        {number, _} -> number
      end

    case actor(sim_id, action_actor_name) do
      nil ->
        {:noreply, put_flash(socket, :error, gettext("The given actor does not exist."))}

      actor ->
        case SimServer.update(sim_id, :offer, %{actor: actor, price: price}) do
          {:ok, info} ->
            {:noreply, socket |> assign(:info, info)}

          {:error, :price_not_in_wt} ->
            {:noreply,
             put_flash(
               socket,
               :error,
               gettext(
                 "The given price does not respect the actor's willingness to pay or accept."
               )
             )}
        end
    end
  end

  def handle_event("user-click-offer", %{"offer" => offer}, socket) do
    {:noreply, socket |> assign(:offer_focus_actor_name, offer)}
  end

  def handle_event("user-click-away-from-offer", _, socket) do
    {:noreply, socket |> assign(:offer_focus_actor_name, nil)}
  end

  def handle_event("accept-price", %{"actors-input-seller" => ""}, socket),
    do: {:noreply, socket}

  def handle_event("accept-price", %{"actors-input-buyer" => ""}, socket),
    do: {:noreply, socket}

  def handle_event(
        "accept-price",
        %{"actors-input-seller" => actor, "price" => price},
        socket
      ) do
    sim_id = socket.assigns.sim_id
    seller = actor(sim_id, actor)
    buyer = actor(sim_id, socket.assigns.offer_focus_actor_name)

    handle_accept(sim_id, seller, buyer, price, socket)
  end

  def handle_event(
        "accept-price",
        %{"actors-input-buyer" => actor, "price" => price},
        socket
      ) do
    sim_id = socket.assigns.sim_id
    buyer = actor(sim_id, actor)
    seller = actor(sim_id, socket.assigns.offer_focus_actor_name)

    handle_accept(sim_id, seller, buyer, price, socket)
  end

  def handle_event("undo-last-action", %{}, socket) do
    {:ok, info} =
      SimServer.update(
        socket.assigns.sim_id,
        :undo,
        %{}
      )

    {:noreply,
     assign(
       socket,
       :info,
       info
     )}
  end

  def handle_event("add-period", %{}, socket) do
    {:ok, info} = SimServer.update(socket.assigns.sim_id, :add_period)
    {:noreply, assign(socket, :info, info)}
  end

  def handle_event("show-period", %{"period" => period_index}, socket) do
    period_index = String.to_integer(period_index)

    {:ok, info} =
      socket.assigns.sim_id
      |> SimServer.update(:change_active_period, %{period: period_index})

    {:noreply,
     assign(
       socket,
       :info,
       info
     )}
  end

  def handle_event("finish-sim", _, socket) do
    sim_id = socket.assigns.sim_id

    info =
      with {:ok, info} <- SimServer.update(sim_id, :step_forward) do
        info
      end

    SimLog.log(:result_viewed, socket.assigns.client_info,
      sim: "market",
      mode: socket.assigns.mode
    )

    {:noreply,
     socket
     |> assign(:step, :result)
     |> assign(:info, info)
     |> assign(:result_tab, :raw)
     |> assign(:raw_tab, :periods)}
  end

  def handle_event("click-tab", %{"tab" => tab}, socket) when tab in ["raw", "graphs"] do
    {:noreply, assign(socket, :result_tab, String.to_existing_atom(tab))}
  end

  def handle_event("click-raw-tab", %{"tab" => tab}, socket)
      when tab in ["periods", "transactions"] do
    {:noreply, assign(socket, :raw_tab, String.to_existing_atom(tab))}
  end

  # handle_info ********************************

  @impl true
  def handle_info(:update, socket) do
    sim_id = socket.assigns.sim_id
    info = SimServer.info(sim_id)
    {:noreply, assign(socket, :info, info)}
  end

  # Supporting Functions ********************************************************

  defp parse_price(price) when is_number(price), do: price

  defp parse_price(price) when is_binary(price) do
    case Float.parse(price) do
      {number, _} -> if number == trunc(number), do: trunc(number), else: number
      :error -> 0
    end
  end

  defp handle_accept(
         sim_id,
         %Actor{} = seller,
         %Actor{} = buyer,
         price,
         socket
       ) do
    price = parse_price(price)

    case SimServer.update(
           sim_id,
           :accept,
           %{seller: seller, buyer: buyer, price: price}
         ) do
      {:ok, info} ->
        {:noreply, socket |> assign(:info, info)}

      {:error, :price_not_in_wt} ->
        {:noreply,
         socket
         |> put_flash(
           :error,
           gettext("The given price does not respect the actor's willingness to pay or accept.")
         )}
    end
  end

  defp actors_file_error(:empty), do: gettext("The file does not contain any actor.")
  defp actors_file_error(:no_buyers), do: gettext("The file must contain at least one buyer.")
  defp actors_file_error(:no_sellers), do: gettext("The file must contain at least one seller.")

  defp actors_file_error({:duplicate_name, name}),
    do: gettext("The name %{name} is used more than once.", name: name)

  defp actors_file_error({:invalid_line, line}),
    do: gettext("Line %{line} must have 3 values: role, name, wt.", line: line)

  defp actors_file_error({:invalid_role, line}),
    do: gettext("Line %{line}: the role must be buyer or seller.", line: line)

  defp actors_file_error({:invalid_name, line}),
    do: gettext("Line %{line}: the name is missing.", line: line)

  defp actors_file_error({:invalid_wt, line}),
    do: gettext("Line %{line}: the wt must be a number.", line: line)

  defp actors_file_error(:not_in_preparation),
    do: gettext("Actors can only be changed before the simulation starts.")

  defp actor(sim_id, look_for_name) do
    %{active_actors: active_actors} = SimServer.info(sim_id)
    Enum.find(active_actors, &(&1.name == look_for_name))
  end
end

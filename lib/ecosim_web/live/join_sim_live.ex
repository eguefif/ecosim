defmodule EcosimWeb.JoinSimLive do
  use EcosimWeb, :live_view

  alias Ecosim.Sim.SimServer

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-sm">
        <.header>
          {gettext("Join a simulation")}
        </.header>

        <.form for={@form} id="join-sim-form" phx-change="validate" phx-submit="join-sim">
          <.input
            field={@form[:code]}
            type="text"
            label={gettext("Simulation code")}
            placeholder={gettext("Enter the code")}
            autocomplete="off"
            phx-debounce="300"
            required
          />
          <.input
            field={@form[:name]}
            type="text"
            label={gettext("Your name")}
            placeholder={gettext("Enter your name")}
            phx-debounce="300"
            required
          />
          <.button
            id="join-sim-button"
            variant="primary"
            phx-disable-with={gettext("Joining...")}
            class="btn btn-primary w-full"
          >
            {gettext("Join")}
          </.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign_form(socket, %{"name" => "", "code" => ""})}
  end

  @impl true
  def handle_event("validate", %{"join" => params}, socket) do
    errors =
      case parse_code(params["code"]) do
        :empty ->
          []

        {:ok, sim_id} ->
          with :ok <- SimServer.simulation?(sim_id),
               :ok <- check_name(sim_id, params["name"]) do
            []
          else
            {:error, reason} -> field_error(reason)
          end

        {:error, reason} ->
          field_error(reason)
      end

    {:noreply, assign_form(socket, params, errors)}
  end

  def handle_event("join-sim", %{"join" => %{"name" => name, "code" => code} = params}, socket) do
    with {:ok, sim_id} <- parse_code(code),
         :ok <- SimServer.simulation?(sim_id),
         :ok <- SimServer.add_participant_to_simulation(sim_id, name) do
      route = SimServer.route_path(sim_id, name)
      {:noreply, socket |> push_navigate(to: route)}
    else
      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, error_message(reason))
         |> assign_form(params, field_error(reason))}

      :empty ->
        {:noreply,
         socket
         |> put_flash(:error, error_message(:no_simulation))
         |> assign_form(params, field_error(:no_simulation))}
    end
  end

  defp assign_form(socket, params, errors \\ []) do
    assign(socket, :form, to_form(params, as: :join, errors: errors))
  end

  # Returns `:empty` for a blank code so we don't flag a field the user has not filled yet.
  defp parse_code(code) when is_binary(code) do
    case String.trim(code) do
      "" ->
        :empty

      trimmed ->
        case Integer.parse(trimmed) do
          {sim_id, ""} -> {:ok, sim_id}
          _ -> {:error, :no_simulation}
        end
    end
  end

  defp parse_code(_), do: :empty

  defp check_name(_sim_id, name) when name in [nil, ""], do: :ok

  defp check_name(sim_id, name) do
    if name in SimServer.sim_participants(sim_id) do
      {:error, :participant_already_present}
    else
      :ok
    end
  end

  defp field_error(:no_simulation), do: [code: {error_message(:no_simulation), []}]

  defp field_error(:participant_already_present),
    do: [name: {error_message(:participant_already_present), []}]

  defp error_message(:no_simulation), do: gettext("There is no simulation for this code")

  defp error_message(:participant_already_present),
    do: gettext("This participant's name is already taken.")
end

defmodule EcosimWeb.SimLive.DemandLive.PreparationLive do
  @moduledoc """
  Preparation step of the demand simulation: define the items the
  participants will price and their budgets, and save or load this setup.

  The parent LiveView must `allow_upload(:setup_file, ...)` and handle the
  `validate-item`, `add-item`, `remove-item`, `set-default-budget`,
  `set-budget`, `reset-budget`, `validate-setup` and `start` events.
  """

  use EcosimWeb, :html

  alias Ecosim.Sim.Demand
  alias Ecosim.Sim.Demand.SetupFile
  alias EcosimWeb.SimLive.DemandLive.Price

  attr :info, :map, required: true, doc: "the demand simulation's preparation info"
  attr :item_form, Phoenix.HTML.Form, required: true
  attr :uploads, :map, required: true
  attr :join_code, :integer, required: true
  attr :mode, :atom, required: true

  def preparation(assigns) do
    ~H"""
    <div id="demand-preparation" class="grid gap-6 lg:grid-cols-[1fr_18rem]">
      <div class="flex min-w-0 flex-col gap-6">
        <section class="card bg-base-100 shadow-md">
          <div class="card-body gap-4">
            <div>
              <h2 class="card-title">{gettext("Items")}</h2>
              <p class="text-sm opacity-70">
                {gettext(
                  "Add the items participants will price. They are shown one at a time, in this order."
                )}
              </p>
            </div>

            <.form
              for={@item_form}
              id="item-form"
              phx-change="validate-item"
              phx-submit="add-item"
              class="flex items-start gap-2"
            >
              <div class="grow">
                <.input
                  field={@item_form[:name]}
                  type="text"
                  placeholder={gettext("e.g. A cup of coffee")}
                  autocomplete="off"
                />
              </div>
              <button id="add-item-btn" class="btn btn-primary transition hover:-translate-y-0.5">
                <.icon name="hero-plus" class="size-5" />
                {gettext("Add")}
              </button>
            </.form>

            <p
              :if={@info.items == []}
              id="no-items"
              class="rounded-lg border-2 border-dashed border-base-300 p-6 text-center text-sm opacity-70"
            >
              {gettext("No item yet. Add at least one item to start.")}
            </p>

            <ol id="items" class="flex flex-col gap-2">
              <li
                :for={{item, position} <- Enum.with_index(@info.items, 1)}
                id={"item-#{item.id}"}
                class="group flex items-center gap-3 rounded-lg bg-base-200 px-4 py-2 transition-colors duration-200 hover:bg-base-300"
              >
                <span class="badge badge-primary badge-sm tabular-nums">{position}</span>
                <span class="grow truncate font-medium">{item.name}</span>
                <button
                  id={"remove-item-#{item.id}"}
                  type="button"
                  class="btn btn-square btn-ghost btn-xs opacity-60 transition group-hover:opacity-100"
                  phx-click="remove-item"
                  phx-value-id={item.id}
                  aria-label={gettext("Remove")}
                >
                  <.icon name="hero-x-mark" class="size-4" />
                </button>
              </li>
            </ol>
          </div>
        </section>

        <.budgets info={@info} />
      </div>

      <aside class="flex flex-col gap-6">
        <div
          :if={@mode == :multi}
          id="join-code"
          class="card bg-base-100 shadow-md"
        >
          <div class="card-body items-center gap-1 text-center">
            <span class="text-sm opacity-70">{gettext("Code")}</span>
            <span class="text-4xl font-bold tabular-nums">{@join_code}</span>
          </div>
        </div>

        <.setup info={@info} uploads={@uploads} />

        <div id="participants-summary" class="card bg-base-100 shadow-md">
          <div class="card-body flex-row items-baseline justify-between">
            <span class="font-semibold">{gettext("Participants")}</span>
            <span id="participants-count" class="text-2xl font-bold tabular-nums">
              {length(@info.participants)}
            </span>
          </div>
        </div>

        <button
          id="start-demand"
          class="btn btn-primary btn-lg transition hover:-translate-y-0.5"
          phx-click="start"
          disabled={@info.items == []}
        >
          <.icon name="hero-play" class="size-5" />
          {gettext("Start")}
        </button>
      </aside>
    </div>
    """
  end

  attr :info, :map, required: true

  defp budgets(assigns) do
    assigns =
      assign(assigns,
        rows: budget_rows(assigns.info),
        default_budget: Price.format(assigns.info.default_budget)
      )

    ~H"""
    <section id="budgets" class="card bg-base-100 shadow-md">
      <div class="card-body gap-4">
        <div>
          <h2 class="card-title">{gettext("Budgets")}</h2>
          <p class="text-sm opacity-70">
            {gettext("A participant's prices for all the items together cannot exceed their budget.")}
          </p>
        </div>

        <form
          id="default-budget-form"
          phx-change="set-default-budget"
          phx-submit="set-default-budget"
          class="flex items-end gap-3"
        >
          <div class="w-40">
            <.input
              type="text"
              inputmode="decimal"
              name="budget"
              id="default-budget"
              label={gettext("Default budget")}
              value={@default_budget}
              autocomplete="off"
              phx-debounce="blur"
            />
          </div>
          <p class="mb-3 text-sm opacity-70">{gettext("for everyone, late joiners included")}</p>
        </form>

        <p
          :if={@rows == []}
          id="no-budget-rows"
          class="rounded-lg border-2 border-dashed border-base-300 p-4 text-center text-sm opacity-70"
        >
          {gettext("Participants will appear here as they join.")}
        </p>

        <div :if={@rows != []} class="overflow-x-auto rounded-box border border-base-300">
          <table id="budgets-table" class="table table-sm">
            <thead>
              <tr>
                <th>{gettext("Participant")}</th>
                <th>{gettext("Budget")}</th>
              </tr>
            </thead>
            <tbody>
              <tr
                :for={{row, index} <- Enum.with_index(@rows)}
                id={"budget-row-#{index}"}
                class="hover"
              >
                <td>
                  <span class="font-medium">{row.name}</span>
                  <span :if={!row.connected?} class="badge badge-ghost badge-sm ml-1">
                    {gettext("not connected")}
                  </span>
                </td>
                <td>
                  <form
                    id={"budget-form-#{index}"}
                    phx-change="set-budget"
                    phx-submit="set-budget"
                    class="flex items-center gap-2"
                  >
                    <.input
                      type="hidden"
                      name="participant"
                      id={"budget-participant-#{index}"}
                      value={row.name}
                    />
                    <div class="w-28">
                      <.input
                        type="text"
                        inputmode="decimal"
                        name="budget"
                        id={"budget-#{index}"}
                        value={row.budget && Price.format(row.budget)}
                        placeholder={@default_budget}
                        autocomplete="off"
                        phx-debounce="blur"
                        class={[
                          "input input-sm w-full",
                          row.budget && "input-primary"
                        ]}
                      />
                    </div>
                    <button
                      :if={row.budget}
                      id={"reset-budget-#{index}"}
                      type="button"
                      class="btn btn-ghost btn-xs mb-2"
                      phx-click="reset-budget"
                      phx-value-participant={row.name}
                      title={gettext("Use the default budget")}
                    >
                      <.icon name="hero-arrow-uturn-left" class="size-4" />
                    </button>
                  </form>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </section>
    """
  end

  # The connected participants, then the names that have their own budget
  # but are not connected (e.g. from a loaded setup). `budget` is nil when the
  # participant has the default budget.
  defp budget_rows(info) do
    absent = info.budgets |> Map.keys() |> Enum.reject(&(&1 in info.participants)) |> Enum.sort()

    Enum.map(info.participants, &%{name: &1, connected?: true, budget: info.budgets[&1]}) ++
      Enum.map(absent, &%{name: &1, connected?: false, budget: info.budgets[&1]})
  end

  attr :info, :map, required: true
  attr :uploads, :map, required: true

  defp setup(assigns) do
    ~H"""
    <div id="setup" class="card bg-base-100 shadow-md">
      <div class="card-body gap-3">
        <div>
          <span class="font-semibold">{gettext("Setup")}</span>
          <p class="text-sm opacity-70">
            {gettext("Save the items and budgets to reuse them in another session.")}
          </p>
        </div>

        <a
          id="download-setup"
          href={
            "data:application/json;charset=utf-8;base64," <>
              Base.encode64(SetupFile.encode(Demand.setup(@info)))
          }
          download="demand-setup.json"
          class="btn btn-secondary btn-sm transition hover:-translate-y-0.5"
        >
          <.icon name="hero-arrow-down-tray" class="size-4" />
          {gettext("Save setup")}
        </a>

        <form id="setup-upload-form" phx-change="validate-setup" phx-submit="validate-setup">
          <label
            for={@uploads.setup_file.ref}
            phx-drop-target={@uploads.setup_file.ref}
            class="btn btn-outline btn-sm w-full transition hover:-translate-y-0.5"
          >
            <.icon name="hero-arrow-up-tray" class="size-4" />
            {gettext("Load setup")}
            <.live_file_input upload={@uploads.setup_file} class="sr-only" />
          </label>
          <p :for={err <- upload_errors(@uploads.setup_file)} class="mt-1 text-sm text-error">
            {upload_error_to_string(err)}
          </p>
          <%= for entry <- @uploads.setup_file.entries do %>
            <p :for={err <- upload_errors(@uploads.setup_file, entry)} class="mt-1 text-sm text-error">
              {upload_error_to_string(err)}
            </p>
          <% end %>
        </form>
      </div>
    </div>
    """
  end

  defp upload_error_to_string(:too_large), do: gettext("The file is too large.")
  defp upload_error_to_string(:not_accepted), do: gettext("Format not accepted (.json only).")
  defp upload_error_to_string(:too_many_files), do: gettext("Only one file is allowed.")
  defp upload_error_to_string(_), do: gettext("Error while uploading.")
end

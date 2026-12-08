defmodule EcosimWeb.SimLive.DemandLive.PreparationLive do
  @moduledoc """
  Preparation step of the demand simulation: define the items the
  participants will price.

  The parent LiveView must handle the `validate-item`, `add-item`,
  `remove-item` and `start` events.
  """

  use EcosimWeb, :html

  attr :info, :map, required: true, doc: "the demand simulation's preparation info"
  attr :item_form, Phoenix.HTML.Form, required: true
  attr :join_code, :integer, required: true
  attr :mode, :atom, required: true

  def preparation(assigns) do
    ~H"""
    <div id="demand-preparation" class="grid gap-6 lg:grid-cols-[1fr_18rem]">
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

        <div id="participants-summary" class="card bg-base-100 shadow-md">
          <div class="card-body gap-2">
            <div class="flex items-baseline justify-between">
              <span class="font-semibold">{gettext("Participants")}</span>
              <span id="participants-count" class="text-2xl font-bold tabular-nums">
                {length(@info.participants)}
              </span>
            </div>
            <div class="flex flex-wrap gap-1">
              <span :for={name <- @info.participants} class="badge badge-ghost">{name}</span>
            </div>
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
end

defmodule EcosimWeb.SimLive.DemandLive.SimLive do
  @moduledoc """
  Sim step of the demand simulation, on the teacher's screen: the current
  item, how many participants have bid on it, and the buttons to move between
  items.

  In one-for-all mode, the teacher types each participant's price.

  The parent LiveView must handle the `previous-item`, `next-item`,
  `show-results` and `teacher-bid` events.
  """

  use EcosimWeb, :html

  alias Ecosim.Sim.Demand
  alias EcosimWeb.SimLive.DemandLive.Price
  alias Phoenix.LiveView.JS

  attr :info, :map, required: true, doc: "the demand simulation's sim info"
  attr :mode, :atom, required: true

  def sim(assigns) do
    assigns =
      assign(assigns,
        bids_count: Demand.current_bids_count(assigns.info),
        participants_count: length(assigns.info.participants),
        last_item?: assigns.info.current_item_index == assigns.info.items_count - 1
      )

    ~H"""
    <div id="demand-sim" class="flex flex-col gap-6">
      <%!-- The id changes with the item, so the card is mounted again and slides in. --%>
      <section
        id={"current-item-card-#{@info.current_item.id}"}
        class="card bg-base-100 shadow-md"
        phx-mounted={slide_in()}
      >
        <div class="card-body items-center gap-4 text-center">
          <span
            id="item-position"
            class="text-xs font-semibold uppercase tracking-widest opacity-60"
          >
            {gettext("Item %{position} / %{count}",
              position: @info.current_item_index + 1,
              count: @info.items_count
            )}
          </span>
          <h2 id="current-item" class="text-3xl font-bold sm:text-4xl">
            {@info.current_item.name}
          </h2>

          <div id="bid-count" class="mt-2 tabular-nums">
            <span class="text-6xl font-bold">{@bids_count}</span>
            <span class="text-3xl opacity-40">/ {@participants_count}</span>
          </div>
          <span class="text-sm opacity-70">{gettext("bids received")}</span>
          <progress
            id="bid-progress"
            class={[
              "progress w-full max-w-md",
              if(@participants_count > 0 and @bids_count == @participants_count,
                do: "progress-success",
                else: "progress-primary"
              )
            ]}
            value={@bids_count}
            max={max(@participants_count, 1)}
          ></progress>
        </div>
      </section>

      <.participants_status :if={@mode != :one_for_all} info={@info} />
      <.teacher_bids :if={@mode == :one_for_all} info={@info} />

      <div class="flex flex-row items-center justify-between gap-2">
        <button
          id="prev-item-btn"
          class="btn btn-ghost"
          phx-click="previous-item"
          disabled={@info.current_item_index == 0}
        >
          <.icon name="hero-arrow-left" class="size-5" />
          {gettext("Previous")}
        </button>

        <button
          :if={!@last_item?}
          id="next-item-btn"
          class="btn btn-primary transition hover:translate-x-0.5"
          phx-click="next-item"
        >
          {gettext("Next item")}
          <.icon name="hero-arrow-right" class="size-5" />
        </button>

        <button
          :if={@last_item?}
          id="show-results-btn"
          class="btn btn-secondary transition hover:-translate-y-0.5"
          phx-click="show-results"
        >
          <.icon name="hero-chart-bar" class="size-5" />
          {gettext("Show results")}
        </button>
      </div>
    </div>
    """
  end

  attr :info, :map, required: true

  defp participants_status(assigns) do
    ~H"""
    <div id="participants-status" class="flex flex-wrap justify-center gap-2">
      <span
        :for={{name, index} <- Enum.with_index(@info.participants)}
        class={[
          "badge gap-1 transition-colors duration-300",
          if(Map.has_key?(@info.current_bids, name),
            do: "badge-success",
            else: "badge-ghost"
          )
        ]}
      >
        <.icon
          name={if(Map.has_key?(@info.current_bids, name), do: "hero-check", else: "hero-clock")}
          class="size-3"
        />
        {name}
        <span id={"remaining-#{index}"} class="tabular-nums opacity-70">
          · {remaining_text(@info, name)}
        </span>
      </span>
    </div>
    """
  end

  attr :info, :map, required: true

  defp teacher_bids(assigns) do
    ~H"""
    <div
      id="teacher-bids"
      class="grid gap-2 rounded-box border border-base-300 p-4 sm:grid-cols-2 lg:grid-cols-3"
    >
      <form
        :for={{name, index} <- Enum.with_index(@info.participants)}
        id={"teacher-bid-form-#{index}"}
        phx-submit="teacher-bid"
        class="flex items-center gap-2"
      >
        <.input type="hidden" name="participant" id={"teacher-bid-participant-#{index}"} value={name} />
        <div class="flex w-28 flex-col">
          <span class="truncate font-medium">{name}</span>
          <span id={"teacher-bid-remaining-#{index}"} class="text-xs opacity-60 tabular-nums">
            {remaining_text(@info, name)}
          </span>
        </div>
        <div class="w-24">
          <.input
            type="text"
            inputmode="decimal"
            name="price"
            id={"teacher-bid-price-#{index}"}
            value={@info.current_bids |> Map.get(name) |> format_bid()}
            class="input input-sm w-full"
          />
        </div>
        <button
          class={[
            "btn btn-sm btn-square mb-2",
            if(Map.has_key?(@info.current_bids, name), do: "btn-success", else: "btn-ghost")
          ]}
          aria-label={gettext("Save")}
        >
          <.icon name="hero-check" class="size-4" />
        </button>
      </form>
    </div>
    """
  end

  defp remaining_text(info, name) do
    gettext("%{price} left", price: Price.format(Demand.remaining_budget(info, name)))
  end

  defp format_bid(nil), do: ""
  defp format_bid(price), do: Price.format(price)

  defp slide_in do
    JS.transition(
      {"ease-out duration-300", "opacity-0 translate-x-8", "opacity-100 translate-x-0"},
      time: 300
    )
  end
end

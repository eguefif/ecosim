defmodule EcosimWeb.CreateSimLive.ChooseSimComponent do
  @moduledoc """
  Step 1 of the simulation creation: choose which simulation to run.
  """

  use EcosimWeb, :html

  import EcosimWeb.CreateSimLive.Transitions, only: [go: 2]

  attr :sim, :string, default: nil, doc: "the currently selected simulation type"

  def choose_sim(assigns) do
    ~H"""
    <div class="flex flex-row gap-[16px]">
      <div class={[@sim == "market" && "aura"]}>
        <div
          id="sim-market"
          class={[
            "card bg-base-100 w-[256px] shadow-md hover:scale-102 hover:pointer transition-transform duration-200 ease-in-out"
          ]}
          phx-click={go("choose-sim", %{sim: "market"})}
        >
          <figure>
            <img src={~p"/images/market-card.jpg"} alt={gettext("Market")} />
          </figure>
          <div class="card-body">
            <h2 class="card-title">
              {gettext("The Market")}
            </h2>
            <p>{gettext("Simulate a market following Vernon Smith's 1962 protocol.")}</p>
          </div>
        </div>
      </div>

      <div class={[@sim == "demand" && "aura"]}>
        <div
          id="sim-demand"
          class="card bg-base-100 w-[256px] shadow-md hover:scale-102 hover:pointer transition-transform duration-200 ease-in-out"
          phx-click={go("choose-sim", %{sim: "demand"})}
        >
          <figure class="h-[144px] bg-gradient-to-br from-primary/20 via-base-200 to-secondary/20">
            <.icon name="hero-arrow-trending-down" class="size-20 text-primary" />
          </figure>
          <div class="card-body">
            <h2 class="card-title">
              {gettext("The Demand Curve")}
            </h2>
            <p>
              {gettext("Build demand curves from the maximum price each participant would pay.")}
            </p>
          </div>
        </div>
      </div>
    </div>
    """
  end
end

defprotocol Ecosim.Sim.SimulationProtocol do
  @type t() :: Ecosim.Sim.Market.t() | Ecosim.Sim.Demand.t()

  @spec update(t(), atom(), map()) :: {:ok, t()} | {:error, term}
  def update(sim, command, params)

  @spec info(t()) :: map()
  def info(sim)

  @spec bot_action(t(), String.t()) :: {:ok, atom(), map()} | :skip | :stop
  def bot_action(sim, bot_name)
end

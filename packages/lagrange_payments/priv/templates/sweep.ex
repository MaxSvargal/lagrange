defmodule MyApp.Payments.Sweep do
  @moduledoc """
  Runs `MyApp.Payments.reconfirm_due/0` every minute. `config :my_app, MyApp.Payments.Sweep, enabled: false`
  leaves it to the caller.
  """

  use GenServer

  @every :timer.minutes(1)

  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    if Application.get_env(:my_app, __MODULE__, [])[:enabled] == false,
      do: :ignore,
      else: {:ok, schedule(nil)}
  end

  @impl true
  def handle_info(:sweep, state) do
    MyApp.Payments.reconfirm_due()
    {:noreply, schedule(state)}
  end

  defp schedule(state) do
    Process.send_after(self(), :sweep, @every)
    state
  end
end

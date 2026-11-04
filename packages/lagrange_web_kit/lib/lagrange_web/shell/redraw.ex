defmodule LagrangeWeb.Shell.Redraw do
  @moduledoc """
  The one scheduler for a view's timed redraw (`testing/FR-045`). It sends
  `message` to `pid` after `ms`. A test that sets `redraw: :manual` under
  `:lagrange_web_kit` with `with_config/2` holds the message for
  `RedrawTest.fire/2` instead; a `:prod` build holds no manual mode.
  A test build emits `[:lagrange, :web, :redraw, :scheduled]` with the message.
  """
  @moduledoc tier: :public

  @doc false
  @spec events() :: [[atom()]]
  def events, do: [[:lagrange, :web, :redraw, :scheduled]]

  @doc "Sends `message` to `pid` after `ms`; returns a reference."
  @spec schedule(pid(), term(), non_neg_integer()) :: reference()
  if Mix.env() == :test do
    def schedule(pid, message, ms) do
      :telemetry.execute([:lagrange, :web, :redraw, :scheduled], %{ms: ms}, %{message: message})

      if Lagrange.Config.get_env(:lagrange_web_kit, :redraw) == :manual do
        ref = make_ref()
        held = Process.get({__MODULE__, :held}, [])
        Process.put({__MODULE__, :held}, [{ref, pid, message, ms} | held])
        ref
      else
        Process.send_after(pid, message, ms)
      end
    end
  else
    def schedule(pid, message, ms), do: Process.send_after(pid, message, ms)
  end
end

defmodule Lagrange.Platform.TestSupport.EventCatalogue do
  @moduledoc "The event types the platform's webhook tests subscribe to."

  def event_types, do: ~w(run.completed run.failed)
end

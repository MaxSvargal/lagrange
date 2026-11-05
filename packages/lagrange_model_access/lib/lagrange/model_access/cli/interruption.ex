defmodule Lagrange.ModelAccess.Cli.Interruption do
  @moduledoc """
  A driver failure that happened after the harness was launched, carrying
  what it emitted before it died.

  `events` is the harness's own stream, unedited and possibly empty, so a
  mid-stream death can still be metered; an absent terminal event meters as
  `:unmeterable`, never zero.
  """
  @moduledoc tier: :public

  @type t :: %__MODULE__{reason: term(), events: [Lagrange.Engine.Harness.Event.t()]}

  @enforce_keys [:reason]
  defstruct [:reason, events: []]
end

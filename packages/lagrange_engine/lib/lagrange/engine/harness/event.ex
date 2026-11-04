defmodule Lagrange.Engine.Harness.Event do
  @moduledoc """
  One line of a harness's output, in this platform's own vocabulary.

  The struct exists so that everything above the wire reads `event.kind` and
  `event.subtype` instead of `%{"type" => "system", "subtype" => "init"}`. The
  vendor's map is still carried, under `raw`, because the fields this platform
  has no name for -- `modelUsage`, `permission_denials`, a provider's error
  text -- are still evidence, and dropping them here would only move the
  literal key read somewhere further from
  `Lagrange.Engine.Roles.Model.Harness.Wire`.

  ⚠️ `raw` is the harness's, so it is UNTRUSTED. Read
  it through `Wire`, which is where a key's meaning is decided, rather than
  indexing it at the point of use.

  `kind` is a closed set, and `:other` is a member of it rather than an error:
  a harness line this platform has no name for is an ordinary occurrence, and
  a decoder that refused one would turn the vendor adding an event type into a
  run failure.
  """
  @moduledoc tier: :public

  @type kind :: :init | :system | :result | :stream | :assistant | :user | :other

  @type t :: %__MODULE__{
          kind: kind(),
          subtype: String.t() | nil,
          raw: map()
        }

  @enforce_keys [:kind, :raw]
  defstruct [:kind, :subtype, :raw]
end

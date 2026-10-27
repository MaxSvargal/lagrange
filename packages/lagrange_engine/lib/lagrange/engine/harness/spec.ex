defmodule Lagrange.Engine.Harness.Spec do
  @moduledoc """
  What one harness invocation runs, as the engine states it (`engine/FR-441`).

  `workspace` is where the child starts (`nil` for none); `storage_path` is the
  invocation's own directory; `attribution` names who the invocation is
  metered to. `opts` carries the launch options the role has resolved. No
  credential is a field: the harness reads its own.
  """

  @enforce_keys [:role, :prompt, :storage_path, :attribution]
  defstruct [
    :role,
    :prompt,
    :profile,
    :workspace,
    :storage_path,
    :attribution,
    tools: [],
    opts: []
  ]

  @type t :: %__MODULE__{
          role: atom(),
          prompt: String.t() | [map()],
          profile: map() | nil,
          tools: [String.t()],
          workspace: String.t() | nil,
          storage_path: String.t(),
          attribution: map(),
          opts: keyword()
        }
end

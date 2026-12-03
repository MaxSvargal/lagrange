defmodule Lagrange.Verification.Recorder do
  @moduledoc """
  Where a recorded violation goes (`verification/FR-005`), named by
  `config :lagrange_resource, Lagrange.Verification.Runtime, recorder:`. A recorder that
  raises is logged and swallowed by `Lagrange.Verification.Runtime`.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]
  @moduledoc tier: :extension

  @type violation :: %{
          subject: String.t(),
          check: :ensures | :invariant | :requires,
          function: String.t(),
          tenant_id: Ecto.UUID.t() | nil,
          run_id: Ecto.UUID.t() | nil,
          detail: map()
        }

  @callback record(violation()) :: any()
end

defmodule Lagrange.Verification.Recorder.Noop do
  @moduledoc "The default recorder: keeps nothing."
  @behaviour Lagrange.Verification.Recorder

  @impl true
  def record(_violation), do: :ok
end

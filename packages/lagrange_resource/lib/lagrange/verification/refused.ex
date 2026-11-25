defmodule Lagrange.Verification.Refused do
  @moduledoc """
  A contract refused in `:refuse` mode (`verification/FR-005`): it names the
  check and blames the caller for a `requires`, the action otherwise. It
  carries no field, so no form shows it against an input.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]

  use Splode.Error, fields: [:subject, :check, :function, :blame], class: :invalid

  @impl true
  def message(e),
    do: "#{e.subject}: #{e.check} #{e.function} does not hold; refused, blaming the #{e.blame}"
end

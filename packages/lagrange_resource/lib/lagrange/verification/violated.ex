defmodule Lagrange.Verification.Violated do
  @moduledoc "A check that does not hold, raised in `:assert` mode (`verification/FR-004`)."

  use Boundary, top_level?: true, check: [in: false, out: false]

  use Splode.Error, fields: [:subject, :check, :function, :example], class: :unknown

  @impl true
  def message(%{example: example} = e) do
    where = if example, do: "#{example} (#{e.subject})", else: e.subject
    "#{where}: #{e.check} #{e.function} does not hold"
  end
end

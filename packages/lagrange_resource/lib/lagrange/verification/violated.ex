defmodule Lagrange.Verification.Violated do
  @moduledoc "A check that does not hold, raised in `:assert` mode (`verification/FR-004`); a `requires` names its caller (`verification/FR-1247`)."

  use Boundary, top_level?: true, check: [in: false, out: false]

  use Splode.Error, fields: [:subject, :check, :function, :example, :caller], class: :unknown

  @impl true
  def message(%{example: example} = e) do
    where = if example, do: "#{example} (#{e.subject})", else: e.subject
    called = if e.caller, do: ", called from #{e.caller}", else: ""
    "#{where}: #{e.check} #{e.function} does not hold#{called}"
  end
end

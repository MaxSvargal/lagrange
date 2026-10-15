defmodule Axonn.Verification.Violated do
  @moduledoc "A check that does not hold, raised in `:assert` mode (`verification/FR-004`)."

  defexception [:subject, :check, :function, :example]

  @impl true
  def message(%{example: example} = e) do
    where = if example, do: "#{example} (#{e.subject})", else: e.subject
    "#{where}: #{e.check} #{e.function} does not hold"
  end
end

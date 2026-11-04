defmodule Gatehouse.Check do
  @moduledoc """
  A check over the project's files: `findings/1` returns what it found under
  the root. A check whose `blocking?/0` is `false` only advises: its findings
  print and its step passes, unless a finding is `blocking: true`.
  """
  @moduledoc tier: :extension

  @callback findings(root :: Path.t()) :: [Gatehouse.Finding.t()]
  @callback blocking?() :: boolean()

  @optional_callbacks blocking?: 0

  @doc "Whether `module`'s findings fail its step."
  def blocking?(module) do
    Code.ensure_loaded(module)
    if function_exported?(module, :blocking?, 0), do: module.blocking?(), else: true
  end
end

defmodule Gatehouse.Finding do
  @moduledoc "One finding of a check: its rule, file, line and message."
  @moduledoc tier: :public
  defstruct [:rule, :file, :line, :message, blocking: false]

  @type t :: %__MODULE__{
          rule: String.t() | nil,
          file: String.t() | nil,
          line: pos_integer() | nil,
          message: String.t(),
          blocking: boolean()
        }

  @doc "`finding` as `file:line: rule: message`."
  def describe(%{} = finding) do
    at = if finding.line, do: "#{finding.file}:#{finding.line}", else: finding.file
    Enum.map_join(Enum.reject([at, finding.rule, finding.message], &is_nil/1), ": ", & &1)
  end
end

defmodule Gatehouse.Mutation.Mutant do
  @moduledoc """
  One planned mutant and, after a run, its outcome (`verification/FR-022`,
  `verification/FR-023`). `patch` locates the mutated clause in its file.
  """

  @type outcome :: :killed | :timeout | :survived | :uncovered | :invalid | :not_run | nil

  @type t :: %__MODULE__{
          id: String.t(),
          file: String.t(),
          line: pos_integer(),
          module: module(),
          function: {atom(), non_neg_integer()},
          operator: atom(),
          from: String.t(),
          to: String.t(),
          tests: [String.t()],
          outcome: outcome(),
          caught_by: %{file: String.t(), line: pos_integer() | nil, test: String.t()} | nil,
          log: String.t() | nil,
          patch: {keyword(), Macro.t()} | nil
        }

  defstruct [
    :id,
    :file,
    :line,
    :module,
    :function,
    :operator,
    :from,
    :to,
    :caught_by,
    :log,
    :patch,
    tests: [],
    outcome: nil
  ]

  @doc "`Mod.fun/arity`."
  def mfa(%__MODULE__{module: module, function: {name, arity}}),
    do: "#{inspect(module)}.#{name}/#{arity}"
end

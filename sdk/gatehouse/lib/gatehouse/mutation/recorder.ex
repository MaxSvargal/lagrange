defmodule Gatehouse.Mutation.Recorder do
  @moduledoc """
  Writes what a mutation run found somewhere a person or a gate reads it,
  named by `mutation: [recorder: ...]`. `opts` holds the flags
  `mix gatehouse.mutate` passed through: `record:`, `accept:`, `mutant:`,
  `reason:` and `to_task:`.
  """

  @callback record(Gatehouse.Mutation.Report.t(), opts :: keyword()) :: :ok
end

defmodule Mix.Tasks.Gatehouse.Openspec.ProtectedPaths do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "The PreToolUse guard that denies a Bash write to a read-only path"
  @moduledoc """
  Reads a PreToolUse hook's JSON from standard input and judges the Bash
  command in it against the `readonly:` paths of `.gatehouse.exs`
  (`verification/FR-1209`). It prints one line `PROTECTED_PATH_DENIED: <why>`
  and exits 2 for a write to a read-only path, and exits 0 for everything
  else, including input it cannot read. It never fails by itself.

      mix gatehouse.openspec.protected_paths < hook.json
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.ProtectedPaths

  @impl Mix.Task
  def run(_argv) do
    input = IO.read(:stdio, :eof)
    input = if is_binary(input), do: input, else: ""

    case ProtectedPaths.hook(input) do
      {0, _} ->
        :ok

      {2, message} ->
        IO.puts("PROTECTED_PATH_DENIED: " <> String.replace(message, "\n", " "))
        System.halt(2)
    end
  end
end

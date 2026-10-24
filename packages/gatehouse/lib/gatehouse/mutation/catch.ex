defmodule Gatehouse.Mutation.Catch do
  @moduledoc """
  An ExUnit formatter a mutant's prelude adds: it writes the first failing
  test's file, line and name as JSON to the path in `GATEHOUSE_MUTANT_CATCH`
  (`verification/FR-023`).
  """

  use GenServer

  @impl true
  def init(_opts), do: {:ok, System.get_env("GATEHOUSE_MUTANT_CATCH")}

  @impl true
  def handle_cast({:test_finished, %{__struct__: ExUnit.Test, state: {kind, _}} = test}, path)
      when kind in [:failed, :invalid] and is_binary(path) do
    if !File.exists?(path) do
      File.write!(
        path,
        JSON.encode!(%{
          file: test.tags[:file],
          line: test.tags[:line],
          test: test.name |> Atom.to_string() |> String.replace_prefix("test ", "")
        })
      )
    end

    {:noreply, path}
  end

  def handle_cast(_event, path), do: {:noreply, path}
end

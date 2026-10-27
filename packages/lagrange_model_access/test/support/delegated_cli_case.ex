defmodule Lagrange.ModelAccess.TestSupport.DelegatedCliCase do
  @moduledoc "Gives each test a real, writable storage path for a confined delegated CLI launch (`model-access/FR-026`)."

  use ExUnit.CaseTemplate

  using do
    quote do
      import Lagrange.ModelAccess.TestSupport.DelegatedCliCase,
        only: [storage_path: 1, with_storage: 2]
    end
  end

  setup context do
    dir =
      Path.join([
        System.tmp_dir!(),
        "delegated-cli",
        "#{context.module |> Module.split() |> List.last()}-#{System.unique_integer([:positive])}"
      ])

    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)

    {:ok, storage_path: dir}
  end

  @doc "The storage path granted to this test."
  def storage_path(%{storage_path: dir}), do: dir

  @doc "Adds this test's storage path to `opts`, leaving an explicit one alone."
  def with_storage(opts, context) do
    Keyword.put_new(opts, :storage_path, storage_path(context))
  end
end

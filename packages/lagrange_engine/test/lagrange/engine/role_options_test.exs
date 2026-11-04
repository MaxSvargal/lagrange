defmodule Lagrange.Engine.RoleOptionsTest do
  @moduledoc "`engine/FR-470`, `engine/FR-472`: every role option names the engine function that reads it; the count against its ceiling is reported."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Explain
  alias Lagrange.Engine.RoleOptions

  @ceiling Path.expand("../../../../../ops/baselines/role_options.ceiling", __DIR__)

  @tag scenario: "engine/FR-472/S4"
  test "a list off the number its ceiling records is reported, never failed" do
    ceiling = @ceiling |> File.read!() |> String.trim() |> String.to_integer()

    with {:error, message} <- RoleOptions.within_ceiling(ceiling),
         do: IO.puts("reported: " <> message)
  end

  setup_all do
    %{reads: Explain.reads()}
  end

  @tag subject: "Lagrange.Engine.RoleOptions.all/0#readers"
  test "each listed reader reads its option", %{reads: reads} do
    for %{name: name, reader: {module, function, arity} = reader} <- RoleOptions.all() do
      Code.ensure_loaded!(module)

      assert function_exported?(module, function, arity),
             "#{name}: #{inspect(module)}.#{function}/#{arity} is not exported"

      assert Enum.any?(reads, &(&1.option == name and Explain.reads?(&1, reader))),
             "#{name}: #{inspect(module)}.#{function}/#{arity} never reads it through " <>
               "Pipelines.capability/3 or roles_with/2"
    end
  end

  @tag subject: "Lagrange.Engine.RoleOptions.all/0#host-readers-merge"
  test "a host's readers override only the options they name" do
    defaults = Map.new(RoleOptions.all(), &{&1.name, &1.reader})
    host = {__MODULE__, :subjects, 1}

    LagrangeTestKit.Config.with_config(:lagrange_engine, %{readers: %{subjects: host}})
    readers = Map.new(RoleOptions.all(), &{&1.name, &1.reader})

    assert readers.subjects == host
    assert readers == %{defaults | subjects: host}
  end

  @tag subject: "Lagrange.Engine.Explain.reads/0#listed"
  test "no engine code reads an option the list does not hold", %{reads: reads} do
    listed = Enum.map(RoleOptions.all(), & &1.name)

    unlisted =
      for read <- reads, read.option not in listed, do: "#{read.file}:#{read.line} #{read.option}"

    assert unlisted == []
  end

  @tag subject: "Lagrange.Engine.RoleOptions.defaults/0"
  test "the defaults the engine reads are the list's" do
    assert Lagrange.Engine.Pipelines.Read.capability_defaults() == RoleOptions.defaults()
  end
end

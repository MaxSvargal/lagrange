defmodule Lagrange.Promoted.NameEachRoleOptionReader.OptionReadersTest do
  @moduledoc """
  Promoted out of the archived change name-each-role-option-reader.

  `engine/FR-470/S1` -- every option names a reader that reads it.
  `engine/FR-470/S2` -- the coder's escalation is explained with its reader.
  `engine/FR-470/S3` -- a stale listing is caught.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Engine.RoleOptions

  @tag subject: "Lagrange.Engine.RoleOptions/every-option-names-reader-that"
  test "every option names a reader that reads it" do
    options = RoleOptions.all()
    assert options != []

    for %{name: name, reader: {module, function, arity}} <- options do
      Code.ensure_loaded!(module)

      assert function_exported?(module, function, arity),
             "#{inspect(name)}: #{inspect(module)}.#{function}/#{arity} is not exported"

      source = File.read!(module.module_info(:compile)[:source])
      assert source =~ ":#{name}", "#{inspect(module)} never names #{inspect(name)}"
    end
  end
end

defmodule Lagrange.ModelAccess.JsonSchemaArgsTest do
  @moduledoc """
  The structured-output flag a launch uses as its document channel. Only a launch that asks for a schema carries one: the CLI
  adds a `StructuredOutput` tool for it, and a research or build launch handed
  that tool would be offered a deliverable it has no use for.
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Args

  @schema %{"type" => "object", "properties" => %{"document" => %{"type" => "string"}}}

  @tag subject: "Lagrange.ModelAccess.Cli.Args/schema-becomes-json-schema-carrying"
  test "🔒 a schema becomes --json-schema carrying it as JSON, ahead of the prompt" do
    args = Args.invocation_args("draft it", json_schema: @schema)

    at = Enum.find_index(args, &(&1 == "--json-schema"))
    assert is_integer(at)
    assert Jason.decode!(Enum.at(args, at + 1)) == @schema
    assert at < Enum.find_index(args, &(&1 == "-p"))
  end

  @tag subject: "Lagrange.ModelAccess.Cli.Args/launch-names-schema-carries-flag"
  test "🔒 a launch that names no schema carries no flag" do
    refute "--json-schema" in Args.invocation_args("research it")
  end
end

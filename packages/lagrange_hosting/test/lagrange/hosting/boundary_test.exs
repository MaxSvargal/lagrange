defmodule Lagrange.Hosting.BoundaryTest do
  use ExUnit.Case, async: true

  @lib Path.expand("../../../lib", __DIR__)

  test "no package module names a product module" do
    offenders =
      for path <- Path.wildcard(Path.join(@lib, "**/*.ex")),
          {line, number} <- path |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          line =~ ~r/\bAxonn(Web)?\./,
          do: "#{Path.relative_to(path, @lib)}:#{number}"

    assert offenders == []
  end
end

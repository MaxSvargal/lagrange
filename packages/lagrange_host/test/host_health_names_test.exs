defmodule LagrangeHost.HostHealthNamesTest do
  @moduledoc "`deployment/FR-223`: every module `host-health.sh` asks the serving release for is one a package defines."
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)
  @script Path.join(LagrangeHost.priv(), "bin/host-health.sh")

  defp defined do
    for file <- Path.wildcard(Path.join(@root, "packages/*/lib/**/*.ex")),
        [_, module] <- Regex.scan(~r/^\s*defmodule ([\w.]+) do/m, File.read!(file)),
        into: MapSet.new(),
        do: module
  end

  @tag scenario: "deployment/FR-223/S1"
  test "each module the health questions call is defined in a package" do
    called =
      for [_, module] <-
            Regex.scan(~r/\b(Lagrange(?:\.[A-Z]\w*)+)\.[a-z_]+[!?]?\(/, File.read!(@script)),
          uniq: true,
          do: module

    assert called != []
    assert Enum.reject(called, &(&1 in defined())) == []
  end
end

defmodule LagrangeHost.ReleaseScriptTest do
  @moduledoc "`deployment/FR-023/S1` and `deployment/FR-099/S2`: what `release.sh` reaches and names."
  use ExUnit.Case, async: true

  @release Path.expand("../priv/bin/release.sh", __DIR__)

  defp code_lines do
    @release
    |> File.read!()
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reject(fn {line, _} -> String.trim_leading(line) =~ ~r/^(#|$)/ end)
  end

  describe "deployment/FR-023/S1" do
    @describetag scenario: "deployment/FR-023/S1"

    @tag subject: "deployment/FR-023/S1"
    test "a deploy runs no ssh, scp or docker, so it needs no remote or registry credential" do
      reaching =
        for {line, n} <- code_lines(),
            line =~ ~r/(^|[\s;|&(`"])(ssh|scp|sftp|rsync|docker|podman)\b/,
            do: "release.sh:#{n}: #{String.trim(line)}"

      assert reaching == [], Enum.join(reaching, "\n")
    end
  end

  describe "deployment/FR-099/S2" do
    @describetag scenario: "deployment/FR-099/S2"

    @tag subject: "deployment/FR-099/S2/release-sh-names-no-product"
    test "release.sh names no product but the old serving path, asked after the framework's" do
      naming =
        for {line, n} <- code_lines(),
            line =~ ~r/axonn|reelsberry/i,
            not (line =~
                   ~r{^\s*"http://127\.0\.0\.1:\$\(slot_port "\$slot" PORT\)/_axonn/serving"\)"}),
            do: "release.sh:#{n}: #{String.trim(line)}"

      assert naming == [], Enum.join(naming, "\n")

      source = File.read!(@release)
      {framework, _} = :binary.match(source, "/_lagrange/serving")
      {old, _} = :binary.match(source, "/_axonn/serving")
      assert framework < old
    end
  end
end

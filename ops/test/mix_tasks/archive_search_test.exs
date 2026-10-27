defmodule Mix.Tasks.ArchiveSearchTest do
  @moduledoc """
  Default search leaves the change archive out (`verification/FR-077`).
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  @tag subject: "verification/FR-077/S1"
  test "a search for a requirement id finds no archive path" do
    assert "openspec/changes/archive/" in (@root
                                           |> Path.join(".ignore")
                                           |> File.read!()
                                           |> String.split("\n"))

    if rg = System.find_executable("rg") do
      {default, _} = System.cmd(rg, ["-l", "verification/FR-045", "."], cd: @root)
      refute default =~ "openspec/changes/archive/"

      {archive, 0} =
        System.cmd(
          rg,
          ["-l", "--no-ignore-dot", "verification/FR-045", "openspec/changes/archive"],
          cd: @root
        )

      assert archive =~ "openspec/changes/archive/"
    end
  end
end

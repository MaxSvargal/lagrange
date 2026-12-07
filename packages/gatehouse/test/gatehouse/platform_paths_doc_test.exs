defmodule Gatehouse.PlatformPathsDocTest do
  @moduledoc "Every task the platform paths document names exists (`verification/FR-9136`)."
  # protects: verification/FR-9136
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @doc_path Path.join(@root, "docs/agents/platform-paths.md")

  defp defined?(task) do
    module = "Mix.Tasks." <> (task |> String.split(".") |> Enum.map_join(".", &Macro.camelize/1))

    @root
    |> Path.join("packages/*/lib/mix/tasks/#{task}.ex")
    |> Path.wildcard()
    |> Enum.any?(&(File.read!(&1) =~ "defmodule #{module} do"))
  end

  @tag scenario: "verification/FR-9136/S1"
  test "verification/FR-9136/S1 every named task exists" do
    tasks =
      for [task] <-
            Regex.scan(~r/`mix ([a-z_.]+)/, File.read!(@doc_path), capture: :all_but_first),
          uniq: true,
          do: task

    assert length(tasks) >= 6
    assert Enum.reject(tasks, &defined?/1) == []
  end
end

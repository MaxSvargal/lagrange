defmodule Gatehouse.OpenSpec.ShippedPluginLoopTest do
  @moduledoc "`platform/FR-220`: the shipped plugin names no external loop."
  use ExUnit.Case, async: true
  # guards: priv/claude_plugin

  @package Path.expand("..", __DIR__)
  @root Path.expand("../..", @package)
  @shipped [".claude-plugin/**", "priv/claude_plugin/**", "usage-rules.md", "usage-rules/**"]

  @tag scenario: "platform/FR-220/S1"
  test "no shipped file is under a pawl/ directory or names pawl" do
    assert pawl_failures() == []
  end

  @tag scenario: "platform/FR-220/S2"
  test "the usage rules name mix lagrange.loop and only priv/ paths that exist" do
    text = File.read!(Path.join(@package, "usage-rules.md"))

    for [path] <- Regex.scan(~r{priv/[\w./-]+[\w/]}, text, capture: :first) do
      assert File.exists?(Path.join(@package, path)), "usage-rules.md names #{path}"
    end

    assert text =~ "mix lagrange.loop"
  end

  defp shipped_files do
    @shipped
    |> Enum.flat_map(&Path.wildcard(Path.join(@package, &1), match_dot: true))
    |> Enum.concat([Path.join(@root, ".claude-plugin/marketplace.json")])
    |> Enum.filter(&File.regular?/1)
  end

  defp pawl_failures do
    for file <- shipped_files(),
        name = Path.relative_to(file, @root),
        failure <-
          if(name =~ ~r{(^|/)pawl/}i, do: ["#{name}: under a pawl/ directory"], else: []) ++
            for(
              {line, n} <- Enum.with_index(String.split(File.read!(file), "\n"), 1),
              line =~ ~r/pawl/i,
              do: "#{name}:#{n}: names pawl"
            ),
        do: failure
  end
end

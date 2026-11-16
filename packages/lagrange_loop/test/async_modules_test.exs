defmodule Lagrange.Loop.AsyncModulesTest do
  # guards: the loop's test modules run side by side unless they touch what the whole node
  # shares, so the suite is not one serial queue of git-heavy tests that outlasts the gate.
  use ExUnit.Case, async: true

  # A connection of its own (`Postgrex.start_link`) works outside the test's sandbox, so the
  # locks it takes reach every other test's transaction.
  @shared [
    "File.cd",
    "Mix.Tasks.Lagrange.Loop.run",
    "Gatehouse.Config.put_override",
    "capture_io(:stderr",
    "Postgrex.start_link"
  ]

  defp modules do
    for file <- Path.wildcard(Path.join(__DIR__, "**/*_test.exs")),
        file != __ENV__.file,
        source = File.read!(file),
        async = Regex.run(~r/^  use [\w.]+, async: (true|false)/m, source),
        do:
          {Path.relative_to(file, __DIR__), async,
           Enum.any?(@shared, &String.contains?(source, &1))}
  end

  test "a module that touches no node-wide state runs async" do
    assert for({file, [_, "false"], false} <- modules(), do: file) == []
  end

  test "a module that changes the working directory, the node's config or stderr runs alone" do
    assert for({file, [_, "true"], true} <- modules(), do: file) == []
  end
end

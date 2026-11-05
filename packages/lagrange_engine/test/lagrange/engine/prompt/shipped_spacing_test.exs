# guards: a shipped prompt holds no run of spaces inside a line
defmodule Lagrange.Engine.Prompt.ShippedSpacingTest do
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Prompt.Fragment

  @tag subject: "Lagrange.Engine.Prompt.Fragment.shipped/1/no-space-runs"
  test "no shipped text carries spaces left over from a joined string" do
    runs =
      for subject <- Fragment.subjects(),
          {call, text} <- Fragment.shipped(subject) || %{},
          line <- String.split(text, "\n"),
          String.trim_leading(line) =~ ~r/\S {2,}\S/,
          do: "#{subject} #{call}: #{line}"

    assert runs == []
  end
end

defmodule Lagrange.Hosting.ScriptTailTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  # guards: agents/FR-310 -- what a tool returns from a sandbox is its output's bounded tail

  alias Lagrange.Hosting.Script

  @tag subject: "Lagrange.Hosting.Script/tail-valid-text-within-limit-ends-output"
  property "the tail is valid text, within the limit, and ends the output" do
    check all(text <- string(:printable, max_length: 400), limit <- integer(4..64)) do
      tail = Script.tail(text, limit)

      assert String.valid?(tail)
      assert byte_size(tail) <= limit
      assert String.ends_with?(text, tail)
      if byte_size(text) <= limit, do: assert(tail == text)
    end
  end
end

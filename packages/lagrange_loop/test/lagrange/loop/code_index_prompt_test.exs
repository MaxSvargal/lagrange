defmodule Lagrange.Loop.CodeIndexPromptTest do
  # protects: the coder prompt names `mix lagrange.where` as the way to find code (coding-loop/FR-1875)
  use ExUnit.Case, async: true

  @tag scenario: "coding-loop/FR-1875/S1"
  test "the coder prompt names the code index command and the task resolves" do
    prompt = Lagrange.Loop.Prompt.system()
    assert prompt =~ "mix lagrange.where QUERY"
    assert prompt =~ "before a grep"
    assert Code.ensure_loaded?(Mix.Tasks.Lagrange.Where)
  end
end

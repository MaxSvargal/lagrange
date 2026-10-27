defmodule LagrangeWebKit.DevTasksCompiledOutTest do
  @moduledoc """
  `testing/FR-087/S4`: the kit's dev tasks compile in `:dev` and `:test`
  only, so a release cannot mint a sign-in link.
  """
  use ExUnit.Case, async: false

  defp elixirc_paths(env) do
    previous = Mix.env()
    Mix.env(env)

    try do
      LagrangeWebKit.MixProject.project()[:elixirc_paths]
    after
      Mix.env(previous)
    end
  end

  @tag subject: "LagrangeWebKit/dev-tasks-compiled-out-of-prod"
  test "testing/FR-087/S4: dev/mix_tasks is compiled in :dev and :test, not :prod" do
    assert "dev/mix_tasks" in elixirc_paths(:dev)
    assert "dev/mix_tasks" in elixirc_paths(:test)
    refute "dev/mix_tasks" in elixirc_paths(:prod)
    assert Code.ensure_loaded?(Mix.Tasks.Lagrange.Dev.SignIn)
  end
end

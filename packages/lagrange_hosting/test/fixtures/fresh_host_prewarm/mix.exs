defmodule LagrangeSandboxPrewarm.MixProject do
  use Mix.Project

  def project,
    do: [app: :lagrange_sandbox_prewarm, version: "0.1.0", elixir: "~> 1.18", deps: deps()]

  defp deps, do: [{:esbuild, "~> 0.10", runtime: false}, {:tailwind, "~> 0.3", runtime: false}]
end

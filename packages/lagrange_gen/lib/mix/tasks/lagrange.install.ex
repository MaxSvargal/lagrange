if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.Lagrange.Install do
    use Boundary, classify_to: LagrangeGen

    @moduledoc "Runs `mix lagrange_gen.install`, its old name."
    @moduledoc deprecated: "Use mix lagrange_gen.install. Removed after 2026-12-31."
    @shortdoc "Deprecated: runs mix lagrange_gen.install, which adds the gates"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange_gen, composes: ["lagrange_gen.install"]}

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Igniter.add_notice("`mix lagrange.install` is now `mix lagrange_gen.install`.")
      |> Igniter.compose_task("lagrange_gen.install", igniter.args.argv)
    end
  end
end

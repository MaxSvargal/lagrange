if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.LagrangePlatform.Install do
    use Boundary, classify_to: Lagrange.Platform.Release

    @moduledoc "Runs `mix lagrange_kernel.install` under the name `mix igniter.install lagrange_platform` looks up."
    @shortdoc "Runs mix lagrange_kernel.install, for mix igniter.install lagrange_platform"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange,
        composes: ["lagrange_kernel.install"],
        schema: [packages: :string]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter),
      do: Igniter.compose_task(igniter, "lagrange_kernel.install", igniter.args.argv)
  end
end

if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Subscriptions do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.subscriptions"
    @moduledoc """
    Sells the plan's `"plans"` as subscriptions: a pricing page, trials
    without a card, renewals each period with retries, cancelling and
    changing plan at `/billing`, and what each plan grants and allows
    enforced on the server (`design/FR-339`, `design/FR-340`,
    `design/FR-341`). Needs accounts and payments.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds subscriptions to the plan's plans"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Igniter.compose_task("lagrange_gen.gen.backend", [])
      |> Igniter.Project.Deps.add_dep({:oban, "~> 2.24"})
      |> Igniter.Project.Deps.add_dep({:ash_oban, "~> 0.8"})
      |> Igniter.Project.Deps.add_dep({:ash_state_machine, "~> 0.2"})
      |> fetch_dependencies()
      |> LagrangeGen.Accounts.Igniter.wire(["subscriptions"], &LagrangeGen.Subscriptions.wire/3)
    end

    defp fetch_dependencies(%Igniter{assigns: %{test_mode?: true}} = igniter), do: igniter
    defp fetch_dependencies(igniter), do: Igniter.apply_and_fetch_dependencies(igniter, yes: true)
  end
end

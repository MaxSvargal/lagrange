if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Organizations do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.organizations"
    @moduledoc """
    Lets people work in organizations: a personal one at sign-up, a switcher
    at `/organizations`, members, roles and invitation links at `/members`,
    and each organization's records kept to it (`design/FR-337`,
    `design/FR-338`). Adds accounts first when the application has none.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds organizations, members, roles and invitations"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Igniter.compose_task("lagrange_gen.gen.backend", [])
      |> LagrangeGen.Accounts.Igniter.wire(["accounts", "organizations"])
    end
  end
end

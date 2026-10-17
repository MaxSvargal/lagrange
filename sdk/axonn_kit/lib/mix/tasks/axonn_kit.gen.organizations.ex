if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnKit.Gen.Organizations do
    @example "mix axonn_kit.gen.organizations"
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
      %Igniter.Mix.Task.Info{group: :axonn_kit, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Igniter.compose_task("axonn_kit.gen.backend", [])
      |> AxonnKit.Accounts.Igniter.wire(["accounts", "organizations"])
    end
  end
end

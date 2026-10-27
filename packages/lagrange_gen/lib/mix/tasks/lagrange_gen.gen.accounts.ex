if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Accounts do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.accounts"
    @moduledoc """
    Lets people sign up and in with a password: `<App>.Accounts.User` and its
    tokens, `/sign-up`, `/sign-in` and `/sign-out`, attempts slowed past a
    limit, and a visitor's rows claimed on sign-in (`design/FR-336`). An
    application that already has them is left as it is.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds sign-up and sign-in with a password"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange_gen, example: @example}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Igniter.compose_task("lagrange_gen.gen.backend", [])
      |> LagrangeGen.Accounts.Igniter.wire(["accounts"])
    end
  end
end

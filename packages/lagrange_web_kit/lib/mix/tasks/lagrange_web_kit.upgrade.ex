if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeWebKit.Upgrade do
    use Boundary, classify_to: LagrangeWebKit
    @example "mix lagrange_web_kit.upgrade 328cb37c 5313d8e7"
    @moduledoc """
    Names each product call of the removed
    `LagrangeWeb.Shell.Canvas.AgentCursors.agent_cursors/1` by file and line
    (`platform/FR-101`), and rewrites nothing. `mix lagrange.upgrade` runs it.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Upgrades a product across the web kit's removals"

    use Igniter.Mix.Task

    alias Lagrange.Product.Upgrade

    @agent_cursors {Module.concat(["LagrangeWeb.Shell.Canvas.AgentCursors"]), :agent_cursors, 1}
    @agent_cursors_answer "the web kit no longer ships it; copy the component into the product"

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example, positional: [:from, :to]}

    @impl Igniter.Mix.Task
    def supports_umbrella?, do: true

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      %{from: from, to: to} = igniter.args.positional

      Upgrade.run(
        igniter,
        from,
        to,
        [
          {"328cb37c", &Upgrade.notice_calls(&1, @agent_cursors, @agent_cursors_answer),
           covers: [
             "module LagrangeWeb.Shell.Canvas.AgentCursors",
             "fun LagrangeWeb.Shell.Canvas.AgentCursors.agent_cursors/1"
           ]}
        ],
        Lagrange.Env.get("LAGRANGE_PATH")
      )
    end
  end
end

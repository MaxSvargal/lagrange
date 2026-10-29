if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeBilling.Upgrade do
    use Boundary, classify_to: Lagrange.Billing.Extension
    @example "mix lagrange_billing.upgrade 46e28e52 e10b9f07"
    @moduledoc """
    Moves billing's config keys from `:lagrange_platform` to
    `:lagrange_billing` when the refs cross the package split
    (`platform/FR-075`). `mix lagrange.upgrade` runs it.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Upgrades a product across billing's package split"

    use Igniter.Mix.Task

    alias Lagrange.Product.Upgrade

    @keys [
      Lagrange.Billing,
      Lagrange.Billing.Rates,
      Lagrange.Billing.Payments,
      :sales_contact_url
    ]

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
        [{"5313d8e7", &Upgrade.move_config(&1, @keys, :lagrange_billing)}],
        Lagrange.Env.get("LAGRANGE_PATH")
      )
    end
  end
end

defmodule LagrangeWeb.Shell.BudgetGate do
  @moduledoc """
  Draws the `:budget_reached` gate's Ask (`agents/FR-426`). Under the run's
  own budget it offers the declared continue; at the plan's hard limit it
  names that limit, the period's figures and the ways on: an upgrade where
  the deployment sells one, and the reset moment. Once the organization has
  left that limit (`limit: :limit_left`) it offers the continue again. The paths and the moment's
  wording come from the product.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Button
  alias Phoenix.LiveView.JS

  attr :facts, :map, default: nil
  attr :error, :map, default: nil
  attr :on_decide, :string, required: true
  attr :target, :any, default: nil
  attr :upgrade_path, :string, required: true
  attr :usage_path, :string, default: nil
  attr :date, :any, default: &Date.to_string/1, doc: "formats `renews_on`"
  attr :moment, :any, default: nil, doc: "formats `renews_at`; `date` of its day when nil"

  def render(%{facts: nil} = assigns), do: ~H""

  def render(assigns) do
    ~H"""
    <div
      data-part="gate"
      data-kind="budget_reached"
      data-limit={@facts.limit}
      role="status"
      class={"relative mt-ax-100 flex flex-col gap-ax-100 rounded-md border border-border bg-muted/40 py-ax-100 pr-ax-400 pl-ax-125 #{Type.at(:prose)}"}
    >
      <button
        :if={@facts.limit == :plan_allowance}
        type="button"
        data-part="gate-close"
        aria-label={gettext("Close")}
        phx-click={JS.hide(to: {:closest, "[data-part=gate]"})}
        class="ax-transition absolute top-ax-50 right-ax-50 inline-flex size-7 items-center justify-center rounded-md text-muted-foreground ax-wash-hover hover:text-accent-foreground ax-focus"
      >
        <.icon name="lucide-x" class="size-4" />
      </button>
      <%= if @facts.limit != :plan_allowance do %>
        <p :if={@facts.limit == :run_budget}>
          {gettext("This run has used %{used} of its %{total} credits.",
            used: @facts.used,
            total: @facts.total
          )}
        </p>
        <p :if={@facts.limit == :limit_left} data-part="limit-left">
          {gettext("This organization has credits again, so this run can continue now.")}
        </p>
        <div>
          <Button.button
            type="button"
            id="studio-budget-continue"
            variant="secondary"
            size="sm"
            phx-click={@on_decide}
            phx-value-action="continue"
            phx-target={@target}
          >
            {if @facts.limit == :limit_left,
              do: gettext("Continue now"),
              else: gettext("Continue — up to %{more} more", more: @facts.more)}
          </Button.button>
        </div>
        <p :if={@error} data-part="gate-error" class="text-destructive">
          {gettext("The run could not continue. Try again.")}
        </p>
      <% else %>
        <p data-part="limit-reason">
          {limit_sentence(@facts)}
          {gettext("That limit paused this run, not the run's own budget.")}
        </p>
        <ul data-part="ways-on" class="flex list-disc flex-col gap-ax-50 pl-ax-200">
          <li :if={@facts[:upgrade?] != false}>
            <.link data-part="upgrade" navigate={@upgrade_path} class="underline underline-offset-2">
              {gettext("Upgrade or buy credits")}
            </.link>
            {gettext("to keep going now.")}
          </li>
          <li :if={@facts[:upgrade?] == false} data-part="no-upgrade">
            {gettext(
              "Upgrading is not available on this deployment: %{product} sets this organization's plan, so there is nothing to buy here.",
              product: Lagrange.Platform.Config.product_name()
            )}
          </li>
          <li :if={@facts.renews_on}>
            {gettext("Credits reset on")}
            <span data-part="renews-on">{renews(assigns)}</span>{gettext(
              ", and this run continues then."
            )}
          </li>
          <li :if={@usage_path}>
            <.link data-part="usage" navigate={@usage_path} class="underline underline-offset-2">
              {gettext("See what used the credits")}
            </.link>
          </li>
        </ul>
      <% end %>
    </div>
    """
  end

  defp limit_sentence(%{period_included: included} = facts) when is_integer(included) do
    gettext(
      "This organization has used %{used} of the %{included} credits its plan includes this period.",
      used: facts[:period_used] || included,
      included: included
    )
  end

  defp limit_sentence(_facts),
    do: gettext("This organization has used the credits its plan includes this period.")

  defp renews(%{moment: moment, facts: %{renews_at: %DateTime{} = at}}) when is_function(moment),
    do: moment.(at)

  defp renews(%{date: date, facts: facts}), do: date.(facts.renews_on)
end

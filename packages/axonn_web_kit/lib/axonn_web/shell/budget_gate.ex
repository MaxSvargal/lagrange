defmodule AxonnWeb.Shell.BudgetGate do
  @moduledoc """
  Draws the `:budget_reached` gate's Ask (`agents/FR-426`). Under the run's
  own budget it offers the declared continue; at the plan's hard limit it
  names the upgrade and the renewal date instead. The upgrade path and the
  date's wording come from the product.
  """
  use Phoenix.Component
  use Gettext, backend: AxonnWeb.Gettext

  alias AxonnWeb.Shell.Type
  alias AxonnWeb.Shell.UI.Button

  attr :facts, :map, default: nil
  attr :error, :map, default: nil
  attr :on_decide, :string, required: true
  attr :target, :any, default: nil
  attr :upgrade_path, :string, required: true
  attr :date, :any, default: &Date.to_string/1, doc: "formats `renews_on`"

  def render(%{facts: nil} = assigns), do: ~H""

  def render(assigns) do
    ~H"""
    <div
      data-part="gate"
      data-kind="budget_reached"
      data-limit={@facts.limit}
      role="status"
      class={"mt-ax-100 flex flex-col gap-ax-100 rounded-md border border-border bg-muted/40 px-ax-125 py-ax-100 #{Type.at(:prose)}"}
    >
      <%= if @facts.limit == :run_budget do %>
        <p>
          {gettext("This run has used %{used} of its %{total} credits.",
            used: @facts.used,
            total: @facts.total
          )}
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
            {gettext("Continue — up to %{more} more", more: @facts.more)}
          </Button.button>
        </div>
        <p :if={@error} data-part="gate-error" class="text-destructive">
          {gettext("The run could not continue. Try again.")}
        </p>
      <% else %>
        <p>
          {gettext("You've used this month's included credits.")}
          <.link
            data-part="upgrade"
            navigate={@upgrade_path}
            class="underline underline-offset-2"
          >
            {gettext("Upgrade to keep going now")}
          </.link>
          <span :if={@facts.renews_on}>
            {gettext("or this run continues on")}
            <span data-part="renews-on">{@date.(@facts.renews_on)}</span>.
          </span>
        </p>
      <% end %>
    </div>
    """
  end
end

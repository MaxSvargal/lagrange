defmodule LagrangeAdminWeb.Filters.OneOfTest do
  @moduledoc """
  `admin-console/FR-057`: a constrained attribute's filter lists its
  declared values.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest
  require Ecto.Query

  alias LagrangeAdminWeb.Filters.OneOf

  defmodule WidenedRuns do
    @moduledoc false
    def adapter_config(:resource), do: LagrangeAdminWeb.WidenedRun
    def filters, do: [state: %{module: OneOf, label: "State"}]
  end

  @moduletag given: [:operator]
  @moduletag signed_in: :operator

  defp run(:done) do
    receipt(:done, %{done_at: DateTime.utc_now()})
  end

  defp run(:retrying) do
    receipt = receipt(:retrying, %{})

    {:ok, job} =
      %{"receipt_id" => receipt.id, "tenant_id" => nil}
      |> Lagrange.Outbox.Workers.RunEffect.new()
      |> Oban.insert()

    Oban.Repo.update_all(
      Oban.config(),
      Ecto.Query.where(Oban.Job, id: ^job.id),
      set: [state: "retryable", attempt: 1]
    )

    receipt
  end

  defp receipt(state, attrs) do
    Ash.Seed.seed!(
      Lagrange.Outbox.Run,
      Map.merge(
        %{
          effect: "one_of_#{state}",
          key: "k-#{System.unique_integer([:positive])}",
          resource: "Lagrange.Test"
        },
        attrs
      )
    )
  end

  defp offered_options(html, name) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(~s(#filter-form select[name="filters[#{name}]"] option))
    |> Enum.map(&{LazyHTML.text(&1), LazyHTML.attribute(&1, "value") |> List.first()})
  end

  defp declared(resource, attribute) do
    for value <- Ash.Resource.Info.field(resource, attribute).constraints[:one_of],
        do: to_string(value)
  end

  @tag criterion: "admin-console/FR-057/S1"
  @tag subject: "LagrangeAdminWeb.EffectRunLive/the-state-filter-offers-the-constraint-s"
  test "the state filter offers the constraint's values and selecting one lists only those runs",
       ctx do
    retrying = run(:retrying)
    done = run(:done)

    {:ok, view, html} = live(ctx.conn, "/effects")

    assert [{"Any state", ""} | offered] = offered_options(html, :state)
    assert Enum.map(offered, &elem(&1, 1)) == declared(Lagrange.Outbox.Run, :state)

    view
    |> form("#filter-form", %{filters: %{state: "retrying"}})
    |> render_change()

    html = render(view)
    assert html =~ retrying.effect
    refute html =~ done.effect, "a run outside the selected state was listed"
  end

  @tag criterion: "admin-console/FR-057/S1"
  @tag subject: "LagrangeAdminWeb.Filters.OneOf/a-value-added-to-the-constraint-appears"
  test "a value added to the constraint appears with no change to the page" do
    html =
      render_component(&OneOf.render_form/1, %{
        live_resource: WidenedRuns,
        field: :state,
        value: nil,
        errors: [],
        form: Phoenix.Component.to_form(%{}, as: :filters)
      })
      |> then(&"<form id=\"filter-form\">#{&1}</form>")

    assert {"paused", "paused"} in offered_options(html, :state),
           "a value the constraint declares is missing from the filter"
  end

  @tag criterion: "admin-console/FR-057/S2"
  @tag subject: "LagrangeAdminWeb.SubscriptionLive/the-subscriptions-status-filter-reads-a-multi"
  test "the subscriptions status filter reads a multi-word status as words", ctx do
    {:ok, _view, html} = live(ctx.conn, "/billing/subscriptions")

    assert [{"Any status", ""} | offered] = offered_options(html, :status)
    assert Enum.map(offered, &elem(&1, 1)) == declared(Lagrange.Billing.Subscription, :status)
    assert {"past due", "past_due"} in offered
  end

  @tag criterion: "admin-console/FR-057/S2"
  @tag subject:
         "LagrangeAdminWeb.WebhookDeliveryLive/the-webhook-deliveries-status-filter-lists-the"
  test "the webhook-deliveries status filter lists the constraint's values in declared order",
       ctx do
    {:ok, _view, html} = live(ctx.conn, "/webhooks/deliveries")

    assert [{"Any status", ""} | offered] = offered_options(html, :status)
    assert Enum.map(offered, &elem(&1, 0)) == declared(Lagrange.Webhooks.Delivery, :status)

    assert Enum.map(offered, &elem(&1, 1)) ==
             Enum.map(Lagrange.Webhooks.Delivery.statuses(), &to_string/1)
  end
end

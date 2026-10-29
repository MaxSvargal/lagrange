defmodule Lagrange.Billing.Workers.RemindPaymentDue do
  @moduledoc """
  Tells an organization's members that its prepaid period's payment is open
  (`billing/FR-029`), once per charge and milestone. A charge paid or closed
  by the time the job runs sends nothing.
  """
  @moduledoc tier: :internal
  use Oban.Worker,
    queue: :notifications,
    max_attempts: 1,
    unique: [keys: [:charge_id, :milestone], period: :infinity]

  alias Lagrange.Accounts.Notification
  alias Lagrange.Billing.Senders.SendPaymentDueEmail
  alias Lagrange.Billing
  alias Lagrange.Billing.{Plan, SubscriptionCharge, Subscriptions}

  @milestones ~w(week day end)a

  @spec remind(SubscriptionCharge.t(), :week | :day | :end) ::
          {:ok, Oban.Job.t()} | {:error, term()}
  def remind(%SubscriptionCharge{} = charge, milestone) when milestone in @milestones do
    %{
      "charge_id" => charge.id,
      "tenant_id" => charge.tenant_id,
      "milestone" => Atom.to_string(milestone)
    }
    |> new()
    |> Oban.insert()
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"charge_id" => id, "tenant_id" => tenant_id} = args}) do
    case Ash.get(SubscriptionCharge, id, tenant: tenant_id, authorize?: false) do
      {:ok, %SubscriptionCharge{state: :requires_action} = charge} ->
        facts = facts(charge, String.to_existing_atom(args["milestone"]))

        tenant_id
        |> Notification.recipients(:payment_due, nil)
        |> Enum.each(&SendPaymentDueEmail.deliver(&1, facts))

      _closed ->
        :ok
    end
  end

  defp facts(charge, milestone) do
    %{
      tenant_id: charge.tenant_id,
      plan: Ash.get!(Plan, charge.plan_id, authorize?: false).key,
      amount: Billing.format_charge(charge),
      due_on: DateTime.to_date(charge.period_start),
      milestone: milestone,
      pay_url: Subscriptions.pay_link(charge)
    }
  end
end

defmodule Lagrange.Billing.Senders.SendPaymentDueEmail do
  @moduledoc """
  Mails one member that their organization's prepaid plan period is due
  (`billing/FR-029`): a week before it ends, a day before, and at the end.
  """
  @moduledoc tier: :internal
  import Swoosh.Email

  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail
  alias Lagrange.Accounts.User

  @label "Payment due"

  @type facts :: %{
          required(:tenant_id) => Ash.UUID.t(),
          required(:plan) => String.t(),
          required(:amount) => String.t(),
          required(:due_on) => Date.t(),
          required(:milestone) => :week | :day | :end,
          required(:pay_url) => String.t()
        }

  @doc "Mails `recipient` the payment `facts` names. Always returns `:ok`."
  @spec deliver(User.t(), facts()) :: :ok
  def deliver(%User{} = recipient, facts) do
    organization = Mail.organization_name(facts.tenant_id)
    locale = recipient.locale

    new()
    |> from(Mail.from_address())
    |> to(to_string(recipient.email))
    |> subject(subject(locale, organization, facts))
    |> html_body(body(locale, organization, facts))
    |> Mail.put_language(locale)
    |> Channel.deliver("payment due notification for #{facts.tenant_id}",
      recipient: %{
        user_id: recipient.id,
        tenant_id: facts.tenant_id,
        subject: :payment_due,
        subject_ref: nil
      }
    )
  end

  defp subject(:ru, organization, %{milestone: :end}),
    do: "Период #{organization} закончился: оплатите план"

  defp subject(:ru, organization, _facts), do: "Пора оплатить план #{organization}"

  defp subject(_en, organization, %{milestone: :end}),
    do: "#{organization}'s plan period ended unpaid"

  defp subject(_en, organization, _facts), do: "#{organization}'s plan payment is due"

  defp body(:ru, organization, facts) do
    """
    <p>План <strong>#{MailLayout.escape(facts.plan)}</strong> в
    <strong>#{MailLayout.escape(organization)}</strong> оплачен до #{facts.due_on}.
    Следующий период стоит #{MailLayout.escape(facts.amount)}.</p>
    <p><a href="#{MailLayout.escape(facts.pay_url)}">Оплатить</a></p>
    """ <> Mail.because(:ru, "Пора платить", Mail.organization_notifications_url())
  end

  defp body(_en, organization, facts) do
    """
    <p>The <strong>#{MailLayout.escape(facts.plan)}</strong> plan of
    <strong>#{MailLayout.escape(organization)}</strong> is paid until #{facts.due_on}.
    The next period costs #{MailLayout.escape(facts.amount)}.</p>
    <p><a href="#{MailLayout.escape(facts.pay_url)}">Pay now</a></p>
    """ <> Mail.because(:en, @label, Mail.organization_notifications_url())
  end
end

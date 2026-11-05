defmodule Lagrange.Billing.Senders.SendPaymentDueEmail do
  @moduledoc """
  Mails one member that their organization's prepaid plan period is due
  (`billing/FR-029`): a week before it ends, a day before, and at the end.
  """
  @moduledoc tier: :internal
  use Gettext, backend: Lagrange.Billing.Gettext

  import Swoosh.Email

  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail
  alias Lagrange.Accounts.User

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
    locale = recipient.locale || Locale.default()

    email =
      Gettext.with_locale(Atom.to_string(locale), fn ->
        new()
        |> from(Mail.from_address())
        |> to(to_string(recipient.email))
        |> subject(subject_line(organization, facts))
        |> html_body(body(locale, organization, facts))
      end)

    email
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

  defp subject_line(organization, %{milestone: :end}),
    do: dgettext("mail", "%{organization}'s plan period ended unpaid", organization: organization)

  defp subject_line(organization, _facts),
    do: dgettext("mail", "%{organization}'s plan payment is due", organization: organization)

  defp body(locale, organization, facts) do
    dgettext(
      "mail",
      """
      <p>The <strong>%{plan}</strong> plan of
      <strong>%{organization}</strong> is paid until %{due_on}.
      The next period costs %{amount}.</p>
      <p><a href="%{pay_url}">Pay now</a></p>
      """,
      plan: MailLayout.escape(facts.plan),
      organization: MailLayout.escape(organization),
      due_on: facts.due_on,
      amount: MailLayout.escape(facts.amount),
      pay_url: MailLayout.escape(facts.pay_url)
    ) <>
      Mail.because(locale, dgettext("mail", "Payment due"), Mail.organization_notifications_url())
  end
end

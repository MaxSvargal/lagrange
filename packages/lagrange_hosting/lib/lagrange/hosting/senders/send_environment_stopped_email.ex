defmodule Lagrange.Hosting.Senders.SendEnvironmentStoppedEmail do
  @moduledoc """
  Mails one person that an environment of one of their projects stopped: the
  sender of the `:environment_stopped` subject.

  The idle sweep stops environments on the platform's clock, and without this
  a builder could not tell a stopped preview from a broken one. The mail does
  not say why it stopped: a deliberate stop and a swept one look the same.

  It never carries the sandbox's logs or anything that ran inside it.

  It takes values, not a registry row;
  `Lagrange.Hosting.Workers.NotifyEnvironmentStoppedWorker` reads the row.
  """
  @moduledoc tier: :public
  import Swoosh.Email

  alias Lagrange.Accounts.MailLayout
  alias Lagrange.Accounts.Notification.Channel
  alias Lagrange.Accounts.Notification.Mail
  alias Lagrange.Accounts.User

  # The row the product's settings view draws for this subject.
  @label "Environment stopped"

  @typedoc """
  The facts this mail is built from. `environment_name` and `project_name` may
  each be `nil`, and the mail then names that thing by its identifier.
  """
  @type facts :: %{
          required(:tenant_id) => Ash.UUID.t(),
          required(:project_ref) => Ash.UUID.t(),
          required(:project_name) => String.t() | nil,
          required(:sandbox_ref) => String.t(),
          required(:environment_name) => String.t() | nil
        }

  @doc """
  Mails `recipient` about the stopped environment `facts` names. Always returns
  `:ok`.
  """
  @spec deliver(User.t(), facts()) :: :ok
  def deliver(%User{} = recipient, facts) do
    %{
      project_ref: project_ref,
      project_name: project_name,
      sandbox_ref: sandbox_ref,
      environment_name: environment_name
    } = facts

    project = Mail.named(project_name, project_ref)
    environment = Mail.named(environment_name, sandbox_ref)
    url = Mail.project_notifications_url(project_ref)

    locale = recipient.locale

    new()
    |> from(Mail.from_address())
    |> to(to_string(recipient.email))
    |> subject(subject_line(locale, project))
    |> html_body(body(locale, project, environment, sandbox_ref, url))
    |> Mail.put_language(locale)
    |> Channel.deliver("environment stopped notification for sandbox #{sandbox_ref}")
  end

  defp subject_line(:ru, project), do: "Окружение в #{project} остановлено"
  defp subject_line(_en, project), do: "An environment stopped in #{project}"

  defp body(:ru, project, environment, sandbox_ref, url) do
    """
    <p>Окружение <strong>#{MailLayout.escape(environment)}</strong> проекта
    <strong>#{MailLayout.escape(project)}</strong> остановлено.</p>
    <p>Окружение #{MailLayout.escape(sandbox_ref)}</p>
    <p>Оно снова запустится, когда к нему обратятся.</p>
    """ <> Mail.because(:ru, "Окружение остановлено", url)
  end

  defp body(_en, project, environment, sandbox_ref, url) do
    """
    <p>The <strong>#{MailLayout.escape(environment)}</strong> environment of
    <strong>#{MailLayout.escape(project)}</strong> has stopped.</p>
    <p>Environment #{MailLayout.escape(sandbox_ref)}</p>
    <p>It starts again the next time something asks for it.</p>
    """ <> Mail.because(:en, @label, url)
  end
end

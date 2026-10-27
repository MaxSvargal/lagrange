defmodule Lagrange.Accounts.IdentityMail do
  @moduledoc """
  Identity mail leaves through a job, not through the transaction that created
  the account.

  AshAuthentication senders run inside the registration transaction, so a
  failing mailer would roll the registration back. `deliver_later/1` only
  inserts an `Oban.Job`: a rolled-back transaction takes the job with it, and a
  failed delivery never takes the account.

  The job carries only `to`, `subject`, `html`, `text` and the mail's
  language, when it has one, not a serialised
  struct. The worker rebuilds the email and applies
  `Lagrange.Mailer.Identity.from/0` at delivery time, so no queued job carries a
  stale sender.

  Retry is the return value:

  - `{:error, {:unreachable, _}}` → `{:error, reason}`; Oban retries, waiting
    `backoff/1` (doubling from half a minute to a cap of half an hour) for as
    long as the link in the mail works (`accounts/FR-032`). A job older than
    that is cancelled unsent.
  - `{:error, {:refused, code, _}}` for a refused credential (401, 403, or no
    key configured; `accounts/FR-009`) is held like the daily limit below,
    because the operator's correction is what changes the answer.
  - `{:error, {:refused, _, _}}` for the request itself and
    `{:error, {:rejected_recipient, _, _}}` → `{:cancel, reason}`; retrying
    would get the same answer and burn the rate limit.
  - `{:error, {:unreachable, {:limited, _, _}}}` — the provider's daily limit
    (`accounts/FR-036`) → `{:snooze, seconds}`: the job is held for an hour and
    does not spend an attempt, until it is two days old, which is inside every
    token the mail carries.

  A cancelled job, and a last failed attempt, is logged at `warning` with the
  recipient and the verdict. That line is the only signal that a person
  registered and was never mailed.
  """

  use Oban.Worker, queue: :identity_mail, max_attempts: 160

  require Logger

  alias Lagrange.Accounts.User
  alias Lagrange.Mailer
  alias Lagrange.Mailer.Identity
  alias Swoosh.Email

  @backoff_cap 30 * 60
  @limited_retry_seconds 60 * 60
  @limited_horizon_seconds 2 * 24 * 60 * 60
  @credential_refusals [401, 403, :not_configured]

  @typedoc "What the worker answers Oban. See the moduledoc."
  @type verdict :: :ok | {:cancel, term()} | {:error, term()} | {:snooze, pos_integer()}

  @doc """
  Enqueue `email` for delivery.

  Safe to call inside a transaction: it only inserts a row.
  """
  @spec deliver_later(Email.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def deliver_later(%Email{} = email) do
    email
    |> args()
    |> __MODULE__.new()
    |> Oban.insert()
  end

  @doc """
  The job arguments for `email`: the four fields that vary between messages.
  """
  @spec args(Email.t()) :: map()
  def args(%Email{} = email) do
    %{
      "to" => Enum.map(email.to, fn {_name, address} -> address end),
      "subject" => email.subject,
      "html" => email.html_body,
      "text" => email.text_body
    }
    |> put_language(email.provider_options[:global_language])
  end

  defp put_language(args, nil), do: args
  defp put_language(args, language), do: Map.put(args, "language", language)

  @doc """
  Deliver `email` synchronously and report what the provider answered.

  For a caller that tells the person "we sent it". Never call this from inside
  a transaction.

  `:ok` means the adapter accepted the message. `:deferred` means the provider
  is at its daily limit and the message is queued for later. Every other
  verdict comes back as `{:error, reason}`.
  """
  @spec deliver_now(Email.t()) :: :ok | :deferred | {:error, term()}
  def deliver_now(%Email{} = email) do
    args = args(email)

    args
    |> email()
    |> Mailer.deliver()
    |> interpret(args)
    |> case do
      :ok -> :ok
      {:error, {:unreachable, {:limited, _, _}} = reason} -> defer(args, reason)
      {:hold, reason} -> defer(args, reason)
      {:cancel, reason} -> {:error, reason}
      {:error, reason} -> {:error, reason}
    end
  end

  defp defer(args, reason) do
    case args |> __MODULE__.new(schedule_in: @limited_retry_seconds) |> Oban.insert() do
      {:ok, _job} -> :deferred
      {:error, _changeset} -> {:error, reason}
    end
  end

  @impl Oban.Worker
  @spec perform(Oban.Job.t()) :: verdict()
  def perform(%Oban.Job{args: args} = job) do
    if link_dead?(job) do
      warn(
        args,
        "Identity mail was not sent: the link in it stopped working first.",
        :link_expired
      )

      {:cancel, :link_expired}
    else
      args
      |> email()
      |> Mailer.deliver()
      |> interpret(args)
      |> case do
        {:error, {:unreachable, {:limited, _, _}} = reason} -> hold(reason, job)
        {:hold, reason} -> hold(reason, job)
        verdict -> note_last_attempt(verdict, job)
      end
    end
  end

  defp hold(reason, %Oban.Job{args: args, inserted_at: inserted_at}) do
    if DateTime.diff(DateTime.utc_now(), inserted_at) >= @limited_horizon_seconds do
      warn(args, "Identity mail was not delivered and will not be retried.", reason)

      {:cancel, reason}
    else
      if match?({:refused, _, _}, reason),
        do: warn(args, "Identity mail is held: the mail provider refuses its credential.", reason)

      {:snooze, @limited_retry_seconds}
    end
  end

  @impl Oban.Worker
  @spec backoff(Oban.Job.t()) :: pos_integer()
  def backoff(%Oban.Job{attempt: attempt}) do
    min(30 * Integer.pow(2, min(attempt - 1, 10)), @backoff_cap)
  end

  defp link_dead?(%Oban.Job{inserted_at: %DateTime{} = inserted_at}) do
    DateTime.diff(DateTime.utc_now(), inserted_at) > link_life()
  end

  defp link_dead?(%Oban.Job{}), do: false

  # The shortest time a link in an identity mail works: the job does not know
  # which strategy minted the one it carries.
  defp link_life do
    confirmation = AshAuthentication.Info.strategy!(User, :confirm_new_user)
    password = AshAuthentication.Info.strategy!(User, :password)

    [confirmation.token_lifetime, password.resettable.token_lifetime]
    |> Enum.map(&seconds/1)
    |> Enum.min()
  end

  defp seconds({count, :days}), do: count * 24 * 60 * 60
  defp seconds({count, :hours}), do: count * 60 * 60
  defp seconds({count, :minutes}), do: count * 60
  defp seconds({count, :seconds}), do: count
  defp seconds(hours) when is_integer(hours), do: hours * 60 * 60

  defp note_last_attempt({:error, reason} = verdict, %Oban.Job{} = job)
       when job.attempt >= job.max_attempts do
    warn(job.args, "Identity mail was not delivered and will not be retried.", reason)

    verdict
  end

  defp note_last_attempt(verdict, _job), do: verdict

  defp warn(args, headline, verdict) do
    Logger.warning("""
    #{headline}

    Recipient: #{inspect(Map.get(args, "to"))}
    Subject: #{inspect(Map.get(args, "subject"))}
    Verdict: #{inspect(verdict, limit: :infinity)}
    """)
  end

  defp email(args) do
    Email.new()
    |> Email.from(Identity.from())
    |> Email.to(recipients(args))
    |> Email.subject(Map.get(args, "subject") || "")
    |> put_body(:html, Map.get(args, "html"))
    |> put_body(:text, Map.get(args, "text"))
    |> restore_language(Map.get(args, "language"))
  end

  defp restore_language(email, nil), do: email

  defp restore_language(email, language),
    do: Email.put_provider_option(email, :global_language, language)

  defp recipients(args) do
    args
    |> Map.get("to", [])
    |> List.wrap()
    |> Enum.map(fn
      address when is_binary(address) -> address
      [name, address] -> {name, address}
    end)
  end

  defp put_body(email, _part, nil), do: email
  defp put_body(email, _part, ""), do: email
  defp put_body(email, :html, body), do: Email.html_body(email, body)
  defp put_body(email, :text, body), do: Email.text_body(email, body)

  defp interpret({:ok, _metadata}, _args), do: :ok

  defp interpret({:error, {:unreachable, _reason} = reason}, _args), do: {:error, reason}

  defp interpret({:error, {:refused, code, _message} = reason}, _args)
       when code in @credential_refusals,
       do: {:hold, reason}

  defp interpret({:error, {kind, _a, _b} = reason}, args)
       when kind in [:refused, :rejected_recipient] do
    warn(args, "Identity mail was not delivered and will not be retried.", reason)

    {:cancel, reason}
  end

  # Anything else an adapter can answer. Retryable on purpose: an unknown
  # outcome is not evidence that re-sending is pointless.
  defp interpret({:error, reason}, _args), do: {:error, {:unreachable, reason}}
end

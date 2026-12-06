defmodule Lagrange.Hosting.Mail do
  @moduledoc """
  What an application sends mail with (`sandbox/FR-1565`): the names its
  environment carries for the platform's submission gate, the project's
  login to it, and the month's cap.

  Settings sit under `config :lagrange_hosting, Lagrange.Hosting.Mail`:
  `gate_host` and `gate_port` (where applications reach the gate and where
  it listens, read from `LAGRANGE_MAIL_GATE_HOST` and
  `LAGRANGE_MAIL_GATE_PORT`), `bind` (the address it listens on),
  `application_domain` (the domain applications send from),
  `relay_username` and `relay_password` (the gate's login at the host relay),
  `default_cap` (1,000 messages a month).

  A host with no `gate_port` delivers no SMTP names (`deployment/FR-364`).
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Actor
  alias Lagrange.Hosting.ApplicationSetting
  alias Lagrange.Hosting.Mail.Outcome
  alias Lagrange.Hosting.Mail.Sender
  alias Lagrange.Hosting.Project

  @cap_name "MAIL_MONTHLY_MESSAGES"
  @default_cap 1_000
  @salt "mail submission logins"

  @doc "Whether this host runs the submission gate."
  @spec enabled?() :: boolean()
  def enabled?, do: is_integer(setting(:gate_port))

  @doc false
  @spec login(String.t(), String.t()) :: {String.t(), String.t()}
  def login(owner_ref, project_ref) do
    username = owner_ref <> "." <> project_ref
    {username, mac(username)}
  end

  @doc "The project `username` and `password` log in as, or `:error`."
  @spec authenticate(term(), term()) :: {:ok, Project.t()} | :error
  def authenticate(username, password) when is_binary(username) and is_binary(password) do
    with [owner_ref, project_ref] <- String.split(username, ".", parts: 2),
         {:ok, _owner} <- Ecto.UUID.cast(owner_ref),
         {:ok, _project} <- Ecto.UUID.cast(project_ref),
         true <- Plug.Crypto.secure_compare(password, mac(username)),
         {:ok, %Project{deleted_at: nil} = project} <-
           Ash.get(Project, project_ref,
             actor: Actor.for_tenant_id(owner_ref),
             not_found_error?: false
           ) do
      {:ok, project}
    else
      _refused -> :error
    end
  end

  def authenticate(_username, _password), do: :error

  @doc """
  The names an environment of `project_ref` carries for sending mail, as
  `%{name:, secret:}` rows; none on a host without the gate.
  """
  @spec deliverables(String.t(), String.t() | nil) :: [%{name: String.t(), secret: String.t()}]
  def deliverables(project_ref, owner_ref) do
    case {enabled?(), owner_ref && fetch(project_ref, owner_ref)} do
      {true, {:ok, %Project{} = project}} ->
        {username, password} = login(owner_ref, project_ref)
        sender = Sender.resolve(project)

        [
          %{name: "SMTP_HOST", secret: setting(:gate_host) || "host.docker.internal"},
          %{name: "SMTP_PORT", secret: to_string(setting(:gate_port))},
          %{name: "SMTP_USERNAME", secret: username},
          %{name: "SMTP_PASSWORD", secret: password},
          %{name: "MAIL_FROM", secret: sender.address}
        ] ++
          reply_to(sender) ++
          [%{name: @cap_name, secret: to_string(cap(project_ref, owner_ref))}]

      _off ->
        []
    end
  end

  defp reply_to(%{reply_to: reply_to}) when is_binary(reply_to),
    do: [%{name: "MAIL_REPLY_TO", secret: reply_to}]

  defp reply_to(_sender), do: []

  @doc "The messages `project_ref` may send in a month: its own setting, else the host's default."
  @spec cap(String.t(), String.t()) :: pos_integer()
  def cap(project_ref, owner_ref) do
    with {:ok, rows} <-
           Hosting.list_application_settings(project_ref, actor: Actor.for_tenant_id(owner_ref)),
         %ApplicationSetting{} = row <- Enum.find(rows, &(&1.name == @cap_name)),
         value when is_binary(value) <- ApplicationSetting.effective(row),
         {count, ""} when count > 0 <- Integer.parse(String.trim(value)) do
      count
    else
      _unset -> setting(:default_cap) || @default_cap
    end
  end

  @doc "How many messages the relay accepted for `project_ref` in the calendar month of `now`."
  @spec sent_this_month(String.t(), String.t(), DateTime.t()) :: non_neg_integer()
  def sent_this_month(project_ref, owner_ref, now) do
    first = DateTime.new!(Date.beginning_of_month(now), ~T[00:00:00.000000], "Etc/UTC")

    next =
      DateTime.new!(
        Date.beginning_of_month(Date.add(Date.end_of_month(now), 1)),
        ~T[00:00:00.000000],
        "Etc/UTC"
      )

    Outcome
    |> Ash.Query.for_read(:sent_between, %{project_ref: project_ref, from: first, to: next})
    |> Ash.count!(actor: Actor.for_tenant_id(owner_ref))
  end

  defp fetch(project_ref, owner_ref),
    do:
      Ash.get(Project, project_ref,
        actor: Actor.for_tenant_id(owner_ref),
        not_found_error?: false
      )

  @doc false
  @spec setting(atom()) :: term()
  def setting(key), do: Lagrange.Config.get_env(:lagrange_hosting, __MODULE__, [])[key]

  defp mac(project_ref) do
    :hmac
    |> :crypto.mac(:sha256, key(), project_ref)
    |> Base.url_encode64(padding: false)
  end

  defp key do
    secret = Lagrange.Config.fetch_env!(:lagrange_kernel, :token_signing_secret)

    case :persistent_term.get({__MODULE__, :key}, nil) do
      {^secret, key} ->
        key

      _underived ->
        key = Plug.Crypto.KeyGenerator.generate(secret, @salt)
        :persistent_term.put({__MODULE__, :key}, {secret, key})
        key
    end
  end
end

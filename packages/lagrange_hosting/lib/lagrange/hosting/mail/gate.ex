defmodule Lagrange.Hosting.Mail.Gate do
  @moduledoc """
  The SMTP submission gate applications send mail to (`sandbox/FR-1565`),
  listening on the sandbox network. It accepts only a project's own login,
  hands each message to `Lagrange.Hosting.Mail.Submission` and answers 250
  for anything it sent or held.

  Options: `:port`, `:bind` (an address tuple), `:ref` (the listener's name)
  and `:caller` (a process whose test overlay and database connection the
  sessions use).
  """
  @moduledoc tier: :public
  @behaviour :gen_smtp_server_session

  alias Lagrange.Hosting.Mail
  alias Lagrange.Hosting.Mail.Submission

  @doc false
  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(options) do
    port = Keyword.get_lazy(options, :port, fn -> Mail.setting(:gate_port) end)
    ref = Keyword.get(options, :ref, __MODULE__)

    :gen_smtp_server.child_spec(ref, __MODULE__,
      port: port,
      address: Keyword.get_lazy(options, :bind, &bind/0),
      sessionoptions: [callbackoptions: %{caller: options[:caller]}]
    )
  end

  @doc false
  @spec port(term()) :: :inet.port_number()
  def port(ref \\ __MODULE__), do: :ranch.get_port(ref)

  defp bind do
    case Mail.setting(:bind) do
      address when is_binary(address) ->
        {:ok, ip} = address |> to_charlist() |> :inet.parse_address()
        ip

      _any ->
        {0, 0, 0, 0}
    end
  end

  @impl true
  def init(_hostname, _count, _peer, %{caller: caller}) do
    if caller, do: Lagrange.Owner.adopt(caller)
    {:ok, "lagrange application mail gate", %{project: nil, recipients: []}}
  end

  @impl true
  def handle_HELO(_hostname, state), do: {:ok, state}

  @impl true
  def handle_EHLO(_hostname, extensions, state),
    do: {:ok, [{~c"AUTH", ~c"PLAIN LOGIN"} | extensions], state}

  @impl true
  def handle_STARTTLS(state), do: state

  @impl true
  def handle_AUTH(_type, username, password, state) do
    case Mail.authenticate(username, password) do
      {:ok, project} -> {:ok, %{state | project: project}}
      :error -> :error
    end
  end

  @impl true
  def handle_MAIL(_from, %{project: nil} = state),
    do: {:error, "530 5.7.0 Authentication required", state}

  def handle_MAIL(_from, state), do: {:ok, %{state | recipients: []}}

  @impl true
  def handle_MAIL_extension(_extension, state), do: {:ok, state}

  @impl true
  def handle_RCPT(to, state), do: {:ok, %{state | recipients: [to | state.recipients]}}

  @impl true
  def handle_RCPT_extension(_extension, state), do: {:ok, state}

  @impl true
  def handle_DATA(_from, recipients, data, %{project: project} = state) do
    answer =
      case Submission.submit(project, recipients, data) do
        {:ok, :sent} -> {:ok, "queued"}
        {:ok, :held} -> {:ok, "queued"}
        {:error, :refused, reason} -> {:error, "554 5.7.1 " <> line(reason)}
        {:error, :failed, reason} -> {:error, "451 4.4.1 " <> line(reason)}
      end

    {elem(answer, 0), elem(answer, 1), %{state | recipients: []}}
  end

  @impl true
  def handle_RSET(state), do: %{state | recipients: []}

  @impl true
  def handle_VRFY(_address, state), do: {:error, "252 not verified", state}

  @impl true
  def handle_other(_verb, _args, state), do: {"500 Error: command not recognized", state}

  @impl true
  def code_change(_old, state, _extra), do: {:ok, state}

  @impl true
  def terminate(reason, state), do: {:ok, reason, state}

  defp line(reason), do: reason |> to_string() |> String.replace(~r/\s+/, " ") |> String.trim()
end

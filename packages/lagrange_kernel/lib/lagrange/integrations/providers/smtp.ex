defmodule Lagrange.Integrations.Providers.Smtp do
  @moduledoc """
  An organization's own mail server, for the `:mail` direction
  (`platform/FR-306` to `platform/FR-308`). Settings: `relay`, `port`, `tls`
  (`:ssl` or `:starttls`), `username`, `from_address` and `from_name`; the
  password is a declared secret.

  The relay name is resolved and every address checked by
  `Lagrange.Http.Destination.address/2` before a socket opens, and the
  connection goes to the checked address with the name kept for SNI and the
  certificate's name check. TLS always verifies the server's certificate
  against `config :lagrange_kernel, Lagrange.Integrations.Providers.Smtp,
  cacerts:`, the system's authorities when unset. `dial:` in the same config,
  a function of `{address, port}`, maps the checked address to the socket a
  test listens on.
  """
  @moduledoc tier: :public
  @behaviour Lagrange.Integrations.Provider

  alias Lagrange.Http.Destination
  alias Lagrange.Integrations.{Context, Failure}
  alias Lagrange.Mailer.Smtp
  alias Swoosh.Adapters.SMTP
  alias Swoosh.Email

  @impl true
  def settings_schema,
    do: [
      relay: [type: :string, required: true],
      port: [type: {:in, 1..65_535}, default: 465],
      tls: [type: {:in, [:ssl, :starttls, "ssl", "starttls"]}, default: :ssl],
      username: [type: :string, required: true],
      from_address: [type: :string, required: true],
      from_name: [type: :string]
    ]

  @impl true
  def secret_fields, do: [:password]

  @impl true
  def check(%Context{} = ctx) do
    with {:ok, options} <- options(ctx) do
      Context.record(ctx, :check, summary(ctx), fn ->
        case open(options) do
          {:ok, socket} ->
            :gen_smtp_client.close(socket)
            {:ok, %{"reply" => "login accepted"}}

          answer ->
            answer |> Smtp.verdict() |> redact(ctx) |> replied()
        end
      end)
    end
  end

  @impl true
  def deliver(%Context{} = ctx, message) do
    with {:ok, options} <- options(ctx) do
      email = email(ctx, message)

      summary =
        ctx
        |> summary()
        |> Map.merge(%{
          "recipients" => length(email.to) + length(email.cc) + length(email.bcc),
          "size" => size(email)
        })

      Context.record(ctx, :deliver, summary, fn ->
        answer = send_mail(email, options)
        result = answer |> Smtp.verdict() |> redact(ctx)

        case answer do
          {:ok, reply} ->
            {result, %{"reply" => "250 " <> (reply |> to_string() |> String.trim())}}

          _refused ->
            replied(result)
        end
      end)
    end
  end

  defp replied({:ok, _receipt} = result), do: {result, %{"reply" => "accepted"}}
  defp replied({:error, %Failure{reason: reason}} = result), do: {result, %{"reply" => reason}}

  defp summary(%Context{settings: settings}) do
    %{
      "server" => settings[:relay],
      "port" => settings[:port],
      "tls" => to_string(tls(settings[:tls])),
      "from" => settings[:from_address]
    }
  end

  defp size(email) do
    email |> SMTP.Helpers.body([]) |> IO.iodata_length()
  rescue
    _exception -> nil
  end

  defp send_mail(email, options) do
    SMTP.deliver(email, options)
  rescue
    exception -> {:error, {:exception, exception}}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  @doc """
  The mail for `message` (`to`, `cc`, `subject`, `text`, `html`,
  `attachments`), from the connection's sender, with `Message-ID` built from
  the message's reference (`platform/FR-307`).
  """
  @spec email(Context.t(), map()) :: Email.t()
  def email(%Context{settings: settings} = ctx, message) do
    from = to_string(settings[:from_address])

    [
      from: {to_string(settings[:from_name] || ""), from},
      to: addresses(message[:to]),
      cc: addresses(message[:cc]),
      subject: to_string(message[:subject] || ""),
      text_body: message[:text],
      html_body: message[:html]
    ]
    |> Email.new()
    |> Email.header("Message-ID", "<#{message_key(ctx)}@#{domain(from)}>")
    |> attach(message[:attachments] || [])
  end

  defp message_key(%Context{reference: reference})
       when is_binary(reference) and reference != "",
       do: reference

  defp message_key(%Context{connection_id: id}), do: "#{id}.#{Ash.UUIDv7.generate()}"

  defp domain(address) do
    case String.split(address, "@") do
      [_local, domain] when domain != "" -> domain
      _other -> "localhost"
    end
  end

  defp addresses(nil), do: []
  defp addresses(address) when is_binary(address), do: [{"", address}]
  defp addresses({_name, _address} = named), do: [named]
  defp addresses(list) when is_list(list), do: Enum.flat_map(list, &addresses/1)

  defp attach(email, attachments) do
    Enum.reduce(attachments, email, fn
      %Swoosh.Attachment{} = attachment, email ->
        Email.attachment(email, attachment)

      %{filename: filename, data: data} = attachment, email ->
        Email.attachment(
          email,
          Swoosh.Attachment.new({:data, data},
            filename: filename,
            content_type: attachment[:content_type] || "application/octet-stream"
          )
        )
    end)
  end

  defp open(options) do
    case :gen_smtp_client.open(options) do
      {:ok, socket} -> {:ok, socket}
      {:error, type, details} -> {:error, {type, details}}
      other -> other
    end
  rescue
    exception -> {:error, {:exception, exception}}
  catch
    kind, reason -> {:error, {kind, reason}}
  end

  @doc false
  @spec options(Context.t()) :: {:ok, keyword()} | {:error, Failure.t()}
  def options(%Context{settings: settings, secrets: secrets}) do
    relay = settings[:relay]

    case Destination.address(relay) do
      {:ok, address} ->
        {address, port} = dial({address, settings[:port]})
        {:ok, session(relay, address, port, tls(settings[:tls]), settings, secrets)}

      {:error, %{kind: :address_refused} = refusal} ->
        {:error, refused("address not allowed: " <> Destination.describe(refusal))}

      {:error, refusal} ->
        {:error, refused(Destination.describe(refusal))}
    end
  end

  defp refused(reason), do: %Failure{reason: reason, permanent?: true, needs_person?: true}

  defp session(relay, address, port, tls, settings, secrets) do
    verified = tls_options(relay)

    base = [
      relay: address |> :inet.ntoa() |> to_string(),
      port: port,
      username: to_string(settings[:username]),
      password: to_string(secrets[:password] || ""),
      auth: :always,
      retries: 0,
      no_mx_lookups: true
    ]

    case tls do
      :ssl -> base ++ [ssl: true, tls: :never, sockopts: verified, tls_options: verified]
      :starttls -> base ++ [ssl: false, tls: :always, tls_options: verified]
    end
  end

  defp tls_options(relay) do
    [
      verify: :verify_peer,
      cacerts: cacerts(),
      server_name_indication: String.to_charlist(relay),
      customize_hostname_check: [
        match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
      ],
      versions: [:"tlsv1.3", :"tlsv1.2"]
    ]
  end

  defp tls(tls) when tls in [:starttls, "starttls"], do: :starttls
  defp tls(_ssl), do: :ssl

  defp cacerts, do: config()[:cacerts] || :public_key.cacerts_get()

  defp dial(target) do
    case config()[:dial] do
      dial when is_function(dial, 1) -> dial.(target)
      _none -> target
    end
  end

  defp config, do: Lagrange.Config.get_env(:lagrange_kernel, __MODULE__, [])

  defp redact({:error, %Failure{reason: reason} = failure}, %Context{} = ctx),
    do: {:error, %{failure | reason: scrub(reason, ctx)}}

  defp redact(answer, _ctx), do: answer

  defp scrub(term, %Context{settings: settings, secrets: secrets}),
    do: Smtp.redact(term, username: settings[:username], password: secrets[:password])
end

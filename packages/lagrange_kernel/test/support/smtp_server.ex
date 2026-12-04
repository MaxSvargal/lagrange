defmodule Lagrange.Platform.TestSupport.SmtpServer do
  @moduledoc """
  A scripted SMTP server over TLS for the SMTP provider's tests
  (`platform/FR-306` to `platform/FR-310`), with its own certificate
  authority.

  `start/1` takes `tls:` (`:ssl` or `:starttls`), `name:` (the name on the
  server's certificate), `username:` and `password:` (the one login it
  accepts) and `data:` (the reply line to a message, `250 2.0.0 queued as
  7F3` by default). It tells the test process `{:smtp_connected, port}`,
  `{:smtp_auth, username}` and `{:smtp_data, from, to, data}`, and answers
  `%{port: port, cacerts: [der]}`.
  """

  defmodule Session do
    @moduledoc "A `gen_smtp_server_session` answering from the options it is started with."
    @behaviour :gen_smtp_server_session

    @impl true
    def init(_hostname, _count, _peer, %{} = options) do
      send(options.test, {:smtp_connected, options.port})
      {:ok, "#{options.name} ESMTP stub", options}
    end

    @impl true
    def handle_HELO(_hostname, state), do: {:ok, 655_360, state}

    @impl true
    def handle_EHLO(_hostname, extensions, state) do
      starttls = if state.tls == :starttls, do: [{~c"STARTTLS", true}], else: []
      {:ok, extensions ++ [{~c"AUTH", ~c"PLAIN LOGIN"}] ++ starttls, state}
    end

    @impl true
    def handle_AUTH(type, username, password, state) when type in [:plain, :login] do
      send(state.test, {:smtp_auth, username})

      if username == state.username and password == state.password,
        do: {:ok, state},
        else: :error
    end

    def handle_AUTH(_type, _username, _password, _state), do: :error

    @impl true
    def handle_MAIL(_from, state), do: {:ok, state}

    @impl true
    def handle_MAIL_extension(_extension, state), do: {:ok, state}

    @impl true
    def handle_RCPT(_to, state), do: {:ok, state}

    @impl true
    def handle_RCPT_extension(_extension, state), do: {:ok, state}

    # A 2xx line goes back as written through the error path, so the client
    # sees the server's exact reply.
    @impl true
    def handle_DATA(from, to, data, state) do
      reply = state.data

      if String.starts_with?(reply, "2"), do: send(state.test, {:smtp_data, from, to, data})
      {:error, String.to_charlist(reply), state}
    end

    @impl true
    def handle_RSET(state), do: state

    @impl true
    def handle_VRFY(_address, state), do: {:error, ~c"252 VRFY disabled", state}

    @impl true
    def handle_other(verb, _args, state),
      do: {[~c"500 Error: command not recognized : '", verb, ~c"'"], state}

    @impl true
    def handle_STARTTLS(state), do: state

    @impl true
    def handle_info(_info, state), do: {:noreply, state}

    @impl true
    def code_change(_old, state, _extra), do: {:ok, state}

    @impl true
    def terminate(reason, state), do: {:ok, reason, state}
  end

  @doc "Starts a server for the calling test; stopped when the test exits."
  @spec start(keyword()) :: %{port: :inet.port_number(), cacerts: [binary()]}
  def start(opts) do
    {:ok, _apps} = Application.ensure_all_started(:ssl)

    tls = Keyword.get(opts, :tls, :ssl)
    name = Keyword.get(opts, :name, "smtp.studio.test")
    {ca_der, cert_der, key} = certificates(name)
    tls_options = [cert: cert_der, key: key]
    listener = :"smtp_stub_#{System.unique_integer([:positive])}"
    port = free_port()

    callback = %{
      test: self(),
      port: port,
      tls: tls,
      name: name,
      username: Keyword.get(opts, :username, "office@studio.test"),
      password: Keyword.get(opts, :password, "Pa55-word!"),
      data: Keyword.get(opts, :data, "250 2.0.0 queued as 7F3")
    }

    server =
      [
        address: {127, 0, 0, 1},
        port: port,
        domain: String.to_charlist(name),
        sessionoptions: [callbackoptions: callback, tls_options: tls_options]
      ] ++ transport(tls, tls_options)

    {:ok, _pid} = :gen_smtp_server.start(listener, Session, server)
    ExUnit.Callbacks.on_exit(fn -> :gen_smtp_server.stop(listener) end)
    %{port: port, cacerts: [ca_der]}
  end

  @public {93, 184, 216, 34}

  @doc """
  Points the calling test's SMTP provider at `server`: every relay name
  resolves to `resolves_to:` (a public address by default), the checked
  address is dialled at the server, told to the test as
  `{:smtp_dialled, address, port}`, and the server's authority is trusted.
  """
  @spec route(%{port: :inet.port_number(), cacerts: [binary()]}, keyword()) :: :ok
  def route(server, opts \\ []) do
    test = self()
    address = Keyword.get(opts, :resolves_to, @public)

    LagrangeTestKit.Config.with_config(:lagrange_kernel, [
      {Lagrange.Http.Destination, resolver: fn _host -> {:ok, [address]} end},
      {Lagrange.Integrations.Providers.Smtp,
       cacerts: server.cacerts,
       dial: fn {dialled, port} ->
         send(test, {:smtp_dialled, dialled, port})
         {{127, 0, 0, 1}, server.port}
       end}
    ])

    :ok
  end

  defp transport(:ssl, tls_options),
    do: [protocol: :ssl, ranch_opts: %{socket_opts: tls_options}]

  defp transport(:starttls, _tls_options), do: [protocol: :tcp]

  defp certificates(name) do
    ca_key = X509.PrivateKey.new_ec(:secp256r1)
    ca = X509.Certificate.self_signed(ca_key, "/CN=Lagrange Test Authority", template: :root_ca)
    key = X509.PrivateKey.new_ec(:secp256r1)

    cert =
      key
      |> X509.PublicKey.derive()
      |> X509.Certificate.new("/CN=#{name}", ca, ca_key,
        extensions: [subject_alt_name: X509.Certificate.Extension.subject_alt_name([name])]
      )

    {X509.Certificate.to_der(ca), X509.Certificate.to_der(cert),
     {:ECPrivateKey, X509.PrivateKey.to_der(key)}}
  end

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :ok = :gen_tcp.close(socket)
    port
  end
end

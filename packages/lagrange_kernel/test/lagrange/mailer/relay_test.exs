defmodule Lagrange.Mailer.RelayTest do
  @moduledoc "`Lagrange.Mailer.Relay` against a scripted SMTP relay (`accounts/FR-085`)."
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Mailer.Relay
  alias Lagrange.Platform.Kernel

  @username "demo@relay.test"
  @password "relay-secret-7f3a"

  defmodule Session do
    @moduledoc "A `gen_smtp_server_session` answering from the script in its options."
    @behaviour :gen_smtp_server_session

    @impl true
    def init(_hostname, _count, _peer, %{} = options),
      do: {:ok, "relay.test ESMTP stub", options}

    @impl true
    def handle_HELO(_hostname, state), do: {:ok, 655_360, state}

    @impl true
    def handle_EHLO(_hostname, extensions, state),
      do: {:ok, extensions ++ [{~c"AUTH", ~c"PLAIN LOGIN"}], state}

    @impl true
    def handle_AUTH(type, username, password, state) when type in [:plain, :login] do
      send(state.test, {:auth, username})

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
    def handle_RCPT(to, state) do
      case state.script[:rcpt] do
        nil -> {:ok, state}
        reply -> {:error, String.to_charlist(reply), Map.put(state, :refused, to)}
      end
    end

    @impl true
    def handle_RCPT_extension(_extension, state), do: {:ok, state}

    @impl true
    def handle_DATA(from, to, data, state) do
      case state.script[:data] do
        nil ->
          send(state.test, {:data, from, to, data})
          {:ok, ~c"queued", state}

        reply ->
          {:error, String.to_charlist(reply), state}
      end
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

  defp start_relay(script) do
    name = :"relay_stub_#{System.unique_integer([:positive])}"

    options = %{test: self(), script: script, username: @username, password: @password}

    {:ok, _pid} =
      :gen_smtp_server.start(name, Session,
        address: {127, 0, 0, 1},
        port: 0,
        domain: ~c"relay.test",
        sessionoptions: [callbackoptions: options]
      )

    on_exit(fn -> :gen_smtp_server.stop(name) end)
    {name, :ranch.get_port(name)}
  end

  defp configure(port) do
    with_config(:lagrange_kernel, [
      {Relay, host: "127.0.0.1", port: port, username: @username, password: @password}
    ])
  end

  defp email do
    Swoosh.Email.new(
      from: {"Demo", "noreply@demo.test"},
      to: {"", "person@example.test"},
      subject: "Confirm your address",
      text_body: "Follow the link to confirm."
    )
  end

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :ok = :gen_tcp.close(socket)
    port
  end

  @tag scenario: "accounts/FR-085/S1"
  test "the relay accepts: sent, received once, with the configured login" do
    {_name, port} = start_relay(%{})
    configure(port)

    assert {:ok, %{}} = Relay.deliver(email(), [])

    assert_receive {:auth, @username}
    assert_receive {:data, "noreply@demo.test", ["person@example.test"], data}
    assert data =~ "Confirm your address"
    refute_receive {:data, _from, _to, _data}, 200
  end

  @tag scenario: "accounts/FR-085/S2"
  test "the relay refuses for good: refused with 550 and the text, no password anywhere" do
    {_name, port} = start_relay(%{rcpt: "550 5.1.1 No such user here"})
    configure(port)

    log =
      capture_log(fn ->
        verdict = Relay.deliver(email(), [])
        send(self(), {:verdict, verdict})
      end)

    assert_received {:verdict, verdict}
    assert {:error, {:refused, 550, text}} = verdict
    assert text =~ "No such user here"
    refute_receive {:data, _from, _to, _data}, 200

    for form <- [@password, Base.encode64(@password)] do
      refute log =~ form
      refute inspect(verdict) =~ form
    end
  end

  @tag scenario: "accounts/FR-085/S2"
  @tag subject: "accounts/FR-085/S2/refusal-with-the-password-comes-back-redacted"
  test "a refusal carrying the password comes back redacted" do
    settings = [username: @username, password: @password]
    plain = Base.encode64(<<0, @username::binary, 0, @password::binary>>)

    answer =
      {:error, {:send, {:permanent_failure, ~c"relay", "535 5.7.8 bad #{plain} #{@password}"}}}

    redacted = answer |> Relay.verdict() |> Relay.redact(settings)

    assert {:error, {:refused, 535, text}} = redacted
    refute text =~ @password
    refute text =~ plain
    assert text =~ "[redacted]"
  end

  @tag scenario: "accounts/FR-085/S3"
  test "the relay is busy, then away: unreachable both times" do
    {name, port} = start_relay(%{data: "451 4.3.0 Try again later"})
    configure(port)

    assert {:error, {:unreachable, {:temporary, 451, text}}} = Relay.deliver(email(), [])
    assert text =~ "Try again later"

    :ok = :gen_smtp_server.stop(name)
    configure(free_port())

    assert {:error, {:unreachable, _reason}} = Relay.deliver(email(), [])
  end

  @tag scenario: "accounts/FR-085/S3"
  @tag subject: "accounts/FR-085/S3/every-gen-smtp-failure-shape-maps"
  test "every gen_smtp failure shape maps to refused or unreachable" do
    host = ~c"relay"

    assert {:error, {:refused, 554, _}} =
             Relay.verdict({:error, {:no_more_hosts, {:permanent_failure, host, "554 no"}}})

    assert {:error, {:refused, :auth_failed, _}} =
             Relay.verdict({:error, {:no_more_hosts, {:permanent_failure, host, :auth_failed}}})

    assert {:error, {:unreachable, {:temporary, 421, _}}} =
             Relay.verdict({:error, {:retries_exceeded, {:temporary_failure, host, "421 busy"}}})

    assert {:error, {:unreachable, {:error, :econnrefused}}} =
             Relay.verdict(
               {:error, {:retries_exceeded, {:network_failure, host, {:error, :econnrefused}}}}
             )

    assert {:error, {:unreachable, :timeout}} = Relay.verdict({:error, :timeout})
  end

  @tag scenario: "accounts/FR-085/S4"
  test "a production boot with the relay and no password stops naming the variable" do
    with_config(:lagrange_kernel, [
      {Lagrange.Mailer, adapter: Relay},
      {Relay, host: "127.0.0.1", port: 587, username: @username, password: " "}
    ])

    error =
      assert_raise ArgumentError, fn ->
        Lagrange.Platform.Application.check!(mailer: fn _declaration -> Kernel.mailer(:prod) end)
      end

    assert error.message =~ "LAGRANGE_MAIL_RELAY_PASSWORD"
    assert {:warn, message} = Kernel.mailer(:dev)
    assert message =~ "LAGRANGE_MAIL_RELAY_PASSWORD"

    with_config(:lagrange_kernel, [
      {Relay, host: "127.0.0.1", port: 587, username: nil, password: @password}
    ])

    assert Kernel.mailer(:prod) == :ok
  end
end

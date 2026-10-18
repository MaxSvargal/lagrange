defmodule Axonn.Mailer.UnisenderGoTest do
  @moduledoc """
  The invariant: for **any** HTTP status and **any** body the provider can
  put on the wire, `Axonn.Mailer.UnisenderGo.deliver/2` answers exactly one of
  four shapes and never raises.

  ## Why a property rather than four example tests

  The four examples are already written, and they are the contract's
  (`contract/unisender_outcomes_test.exs`, `accounts/FR-009`). What they cannot
  say is what happens at the statuses nobody picked.

  ⚠️ An unmatched status raising `CaseClauseError` inside the `Swoosh.Adapter`
  runs inside the registration transaction, so it loses the account, not just
  an email. The invariant is totality, which a generator can check.

  ⚠️ `async: false`: binding a `Swoosh.ApiClient` is global state.
  """
  # Sync: swaps the node-wide Swoosh :api_client.
  use ExUnit.Case, async: false
  use ExUnitProperties

  alias Axonn.Mailer.UnisenderGo
  alias Axonn.Mailer.UnisenderGo.Credential

  defmodule Client do
    @moduledoc "A `Swoosh.ApiClient` answering whatever was put in `:persistent_term`."
    @behaviour Swoosh.ApiClient

    @impl true
    def init, do: :ok

    @impl true
    def post(_url, _headers, _body, _email),
      do: :persistent_term.get({__MODULE__, :response})
  end

  setup do
    previous_client = Application.get_env(:swoosh, :api_client)
    previous_credential = Application.get_env(:axonn, Credential)

    Application.put_env(:swoosh, :api_client, Client)
    Application.put_env(:axonn, Credential, key: "property-key")

    on_exit(fn ->
      Application.put_env(:swoosh, :api_client, previous_client)
      :persistent_term.erase({Client, :response})

      if previous_credential,
        do: Application.put_env(:axonn, Credential, previous_credential),
        else: Application.delete_env(:axonn, Credential)
    end)

    :ok
  end

  defp email do
    Swoosh.Email.new()
    |> Swoosh.Email.from({"Axonn", "noreply@axonn.test"})
    |> Swoosh.Email.to("recipient@example.test")
    |> Swoosh.Email.subject("subject")
    |> Swoosh.Email.html_body("<p>body</p>")
  end

  # Valid JSON the provider plausibly emits, invalid JSON, and empty. The valid
  # branch deliberately includes both a success envelope and an error one, and a
  # `failed_emails` naming the recipient -- the three bodies that select
  # different arms of the mapping at one and the same status.
  defp body do
    StreamData.one_of([
      StreamData.constant(
        ~s({"status":"success","job_id":"j","emails":["recipient@example.test"]})
      ),
      StreamData.constant(
        ~s({"status":"success","job_id":"j","failed_emails":{"recipient@example.test":"invalid"}})
      ),
      StreamData.constant(~s({"status":"error","message":"nope","code":1})),
      StreamData.constant(~s({})),
      StreamData.constant("<html>502 Bad Gateway</html>"),
      StreamData.constant("{not json"),
      StreamData.constant(""),
      StreamData.map(StreamData.string(:printable, max_length: 24), & &1)
    ])
  end

  defp answer do
    StreamData.one_of([
      StreamData.bind(StreamData.integer(200..599), fn status ->
        StreamData.map(body(), &{:ok, status, [], &1})
      end),
      StreamData.constant({:error, :timeout}),
      StreamData.constant({:error, %RuntimeError{message: "closed"}})
    ])
  end

  defp one_of_four?(outcome) do
    case outcome do
      {:ok, %{id: _id}} ->
        true

      {:error, {:rejected_recipient, address, verdict}} ->
        is_binary(address) and is_binary(verdict)

      {:error, {:refused, code, message}} ->
        (is_integer(code) or code == :not_configured) and is_binary(message)

      {:error, {:unreachable, _reason}} ->
        true

      _other ->
        false
    end
  end

  @tag subject: "Axonn.Mailer.UnisenderGo/status-body-maps-exactly-one"
  property "🔒 every status and body maps to exactly one of four answers, and none raises" do
    check all(response <- answer(), max_runs: 200) do
      :persistent_term.put({Client, :response}, response)

      outcome = UnisenderGo.deliver(email(), [])

      assert one_of_four?(outcome),
             """
             `deliver/2` answered a shape no caller handles.

             Provider answer: #{inspect(response, limit: :infinity)}
             Adapter outcome: #{inspect(outcome, limit: :infinity)}
             """

      # ⚠️ `deliver/2` ends in a catch-all, so totality alone would let a dropped
      # status branch fall through it. `:unrecognized` is reserved for a
      # non-`Swoosh.ApiClient` answer; every documented shape has its own clause.
      refute match?({:error, {:unreachable, {:unrecognized, _term}}}, outcome),
             """
             A well-formed client answer fell through to the catch-all, which
             means the clause that should have read it is missing.

             Provider answer: #{inspect(response, limit: :infinity)}
             Adapter outcome: #{inspect(outcome, limit: :infinity)}
             """
    end
  end

  @tag subject: "Axonn.Mailer.UnisenderGo/unconfigured-node-refuses-response-having"
  property "🔒 an unconfigured node refuses at every response, having dialled nothing" do
    Application.delete_env(:axonn, Credential)

    check all(response <- answer(), max_runs: 200) do
      # ⚠️ Nothing is put in `:persistent_term`, so the stub would raise if it
      # were reached. The refusal has to happen before the call.
      :persistent_term.erase({Client, :response})
      _unused = response

      assert {:error, {:refused, :not_configured, message}} = UnisenderGo.deliver(email(), [])
      assert message =~ "UNISENDER_GO_API_KEY"
    end
  end
end

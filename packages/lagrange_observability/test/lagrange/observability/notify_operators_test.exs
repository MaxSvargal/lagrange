defmodule Lagrange.Observability.NotifyOperatorsTest do
  @moduledoc """
  The operator chat beside the mail (`observability/FR-005/S2`,
  `deployment/FR-033/S1`).
  """
  use Lagrange.Observability.DataCase, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Swoosh.TestAssertions

  alias Lagrange.Accounts.Notification.Telegram
  alias Lagrange.Observability.Alert
  alias Lagrange.Observability.Effects.NotifyOperators

  @chat "-1001"
  @telegram [
    bot_token: "test-bot-token",
    bot_username: "acme_test_bot",
    req_options: [plug: {Req.Test, Telegram}, retry: false]
  ]

  setup do
    {:ok, _operator} = Lagrange.Operators.create_operator("ops@example.com", authorize?: false)
    test = self()
    Req.Test.set_req_test_to_shared()
    with_config(:lagrange_kernel, [{Telegram, @telegram}])

    Req.Test.stub(Telegram, fn conn ->
      {:ok, raw, conn} = Plug.Conn.read_body(conn)
      send(test, {:telegram, Jason.decode!(raw)})
      Req.Test.json(conn, %{ok: true, result: %{}})
    end)

    :ok
  end

  defp chat,
    do:
      with_config(:lagrange_kernel, [{Telegram, Keyword.put(@telegram, :operator_chat_id, @chat)}])

  defp fire(rule) do
    Alert
    |> Ash.Changeset.for_create(
      :fire,
      %{rule: rule, resolves: :condition, burn: 14.4, fired_at: DateTime.utc_now()},
      authorize?: false
    )
    |> Ash.create!()
  end

  @tag subject: "Lagrange.Observability.Effects.NotifyOperators/mails-and-posts-chat"
  test "a firing alert mails every operator and posts its rule to the operator chat" do
    chat()
    alert = fire("acme.slo.test.chat")

    assert :ok = NotifyOperators.run(%{"id" => alert.id}, %{})

    assert_email_sent(to: "ops@example.com")
    assert_received {:telegram, %{"chat_id" => @chat, "text" => text}}
    assert text =~ "acme.slo.test.chat"
    assert text =~ "14.4"
  end

  @tag subject: "Lagrange.Observability.Effects.NotifyOperators/chat-refusal-still-mails"
  test "a chat that refuses the post still leaves every operator mailed" do
    chat()

    Req.Test.stub(Telegram, fn conn ->
      conn |> Plug.Conn.put_status(403) |> Req.Test.json(%{ok: false})
    end)

    alert = fire("acme.slo.test.refused")

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert :ok = NotifyOperators.run(%{"id" => alert.id}, %{})
      end)

    assert_email_sent(to: "ops@example.com")
    assert log =~ "operator chat"
  end

  @tag subject: "Lagrange.Observability.Effects.NotifyOperators/no-chat-posts-nothing"
  test "no operator chat configured posts nothing" do
    alert = fire("acme.slo.test.nochat")

    assert :ok = NotifyOperators.run(%{"id" => alert.id}, %{})

    assert_email_sent(to: "ops@example.com")
    refute_received {:telegram, _body}
  end

  @tag subject: "Lagrange.Observability.Effects.NotifyOperators/drift-names-role-and-task"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a drift alert names the role and task, never the diff", %{tmp_dir: dir} do
    path = Path.join(dir, "drift.json")

    File.write!(path, """
    {"checked_at": "2026-10-25T03:00:00Z", "changed": 1, "failed": 0,
     "findings": [{"role": "access", "task": "sshd drop-in", "status": "changed",
                   "diff": "-PermitRootLogin no\\n+PermitRootLogin yes"}]}
    """)

    chat()
    with_config(:lagrange_observability, drift_path: path)
    with_config(:lagrange_kernel, admin_base_url: "https://admin.example.com")
    alert = fire("host.drift")

    assert :ok = NotifyOperators.run(%{"id" => alert.id}, %{})

    assert_received {:telegram, %{"text" => text}}
    assert text =~ "access : sshd drop-in (changed)"
    assert text =~ "https://admin.example.com/observability"
    refute text =~ "PermitRootLogin"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "the notification's link stays absolute with no admin host set", %{tmp_dir: dir} do
    path = Path.join(dir, "drift.json")

    File.write!(path, ~s({"changed": 0, "failed": 0, "findings": []}))

    chat()
    with_config(:lagrange_observability, drift_path: path)

    with_config(:lagrange_kernel,
      admin_base_url: nil,
      identity_base_url: "https://studio.example.com/"
    )

    alert = fire("host.drift")

    assert :ok = NotifyOperators.run(%{"id" => alert.id}, %{})

    assert_received {:telegram, %{"text" => text}}
    assert text =~ "https://admin.studio.example.com/observability"
  end
end

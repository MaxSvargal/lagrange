defmodule Lagrange.OperatorCommandsTest do
  @moduledoc "Declared operator commands, run by `Lagrange.Platform.Release.op/2` and `mix lagrange.op` (`platform/FR-225`)."
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureIO
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Accounts.Notification.Telegram

  @tag scenario: "platform/FR-225/S1"
  @tag subject: "platform/FR-225/S1/a-declared-command-runs-in-a-release"
  test "telegram.register registers the webhook and prints it" do
    with_config(:lagrange_kernel, [
      {Telegram,
       bot_token: "123:abc",
       bot_username: "shop_bot",
       webhook_secret: "s3cret",
       req_options: [plug: {Req.Test, __MODULE__}, retry: false]}
    ])

    test = self()

    Req.Test.stub(__MODULE__, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:telegram, conn.request_path, Jason.decode!(body)})
      Req.Test.json(conn, %{"ok" => true, "result" => true})
    end)

    out = capture_io(fn -> Lagrange.Platform.Release.op("telegram.register", []) end)

    assert_received {:telegram, "/bot123:abc/setWebhook",
                     %{"url" => url, "secret_token" => "s3cret"}}

    assert String.ends_with?(url, "/webhooks/telegram")
    assert out =~ "telegram -- webhook: #{url}"
  end

  @tag scenario: "platform/FR-225/S2"
  @tag subject: "platform/FR-225/S2/an-unknown-command"
  test "an unknown name exits non-zero listing the declared commands" do
    LagrangeTestKit.Shell.capture()

    assert catch_exit(Mix.Tasks.Lagrange.Op.run(["nope"])) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [listing]}

    assert listing =~ ~s(no operator command "nope")

    for {name, _mfa, summary} <- Lagrange.Platform.Release.operator_commands() do
      assert listing =~ "#{name} -- #{summary}"
    end

    assert listing =~ "telegram.register"
    assert listing =~ "operators.create"
  end

  @tag scenario: "platform/FR-323/S1"
  @tag subject: "platform/FR-323/S1/backfill-gives-an-operator-its-account"
  test "operators.backfill_studio_accounts gives an operator without one its account" do
    {:ok, house} = Lagrange.Tenancy.provision_house_tenant(authorize?: false)

    operator =
      Ash.Seed.seed!(Lagrange.Operators.Operator, %{
        email: "backfill-#{System.unique_integer([:positive])}@example.test",
        house_tenant_id: house.id
      })

    assert {:ok, nil} =
             Lagrange.Accounts.operator_account(operator.id,
               authorize?: false,
               not_found_error?: false
             )

    LagrangeTestKit.Shell.capture()
    Mix.Tasks.Lagrange.Op.run(["operators.backfill_studio_accounts"])

    assert_received {:mix_shell, :info, [line]}
    assert line =~ "each have a studio account"

    assert {:ok, account} = Lagrange.Accounts.operator_account(operator.id, authorize?: false)

    assert {:ok, %{}} =
             Lagrange.Accounts.membership_for(account.id, house.id, authorize?: false)
  end
end

defmodule Lagrange.Hosting.Mail.GateTest do
  @moduledoc "`sandbox/FR-1565`: an application submits mail to the platform by standard SMTP names."
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.Hosting.Test.MailCase

  alias Lagrange.Hosting

  @moduletag :capture_log

  setup context do
    start_gate(context)
    :ok
  end

  @tag scenario: "sandbox/FR-1565/S1"
  test "a message reaches the relay once and is recorded without an address" do
    project = project()
    names = names(project)

    assert {:ok, _receipt} = send_mail(names)

    assert_receive {:relay, _from, ["customer@example.test"], raw}
    refute_receive {:relay, _from, _to, _raw}, 50
    assert raw =~ "It is ready."

    assert [row] = Hosting.list_mail_outcomes!(project.id, authorize?: false)
    assert row.outcome == :sent
    assert row.channel == :mail
    assert row.recipients == 1
    refute inspect(row) =~ "customer@example.test"
  end

  @tag scenario: "sandbox/FR-1565/S2"
  test "another project's login is refused and nothing reaches the relay" do
    a = project("bakery")
    b = project("florist")

    assert {:error, {_type, {:permanent_failure, _host, :auth_failed}}} =
             send_mail(names(a),
               username: names(b)["SMTP_USERNAME"],
               password: names(a)["SMTP_PASSWORD"]
             )

    assert {:error, {_type, {:permanent_failure, _host, :auth_failed}}} =
             send_mail(names(a), username: Ash.UUID.generate())

    refute_receive {:relay, _from, _to, _raw}, 100
    assert Hosting.list_mail_outcomes!(a.id, authorize?: false) == []
    assert Hosting.list_mail_outcomes!(b.id, authorize?: false) == []
  end
end

defmodule Lagrange.Hosting.Mail.SenderTest do
  @moduledoc "`sandbox/FR-1567`: the product names a project's sender."
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.Hosting.Test.MailCase

  alias Lagrange.Hosting

  @moduletag :capture_log

  defmodule Product do
    @moduledoc false
    def mail_sender(_project),
      do: %{name: "Bakery", address: "bakery@apps.example.test", reply_to: "owner@example.test"}
  end

  setup context do
    start_gate(context, settings: [product: Product])
    project = project("anything")
    %{project: project, names: names(project)}
  end

  @tag scenario: "sandbox/FR-1567/S1"
  test "the callback's sender is used with its reply-to", %{names: names} do
    assert {:ok, _receipt} = send_mail(names)

    assert_receive {:relay, "bakery@apps.example.test", _to, raw}
    assert header(raw, "from") =~ "Bakery"
    assert header(raw, "from") =~ "<bakery@apps.example.test>"
    assert header(raw, "reply-to") == "owner@example.test"
  end

  @tag scenario: "sandbox/FR-1567/S2"
  test "a foreign From is replaced and the message is sent", %{project: project, names: names} do
    assert {:ok, _receipt} = send_mail(names, from: "ceo@bank.example")

    assert_receive {:relay, from, _to, raw}
    assert from == "bakery@apps.example.test"
    refute header(raw, "from") =~ "bank.example"
    assert header(raw, "from") =~ "<bakery@apps.example.test>"

    assert [%{outcome: :sent}] = Hosting.list_mail_outcomes!(project.id, authorize?: false)
  end
end

defmodule Lagrange.Hosting.SmsTest do
  @moduledoc "`platform/FR-344`: a text with no provider is recorded and not sent."
  use Lagrange.Platform.DataCase, async: true

  import Plug.Test, only: [conn: 3]

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Sms
  alias Lagrange.Hosting.Test.Endpoint

  @moduletag :capture_log

  setup do
    project =
      Ash.create!(Lagrange.Hosting.Project, %{owner_ref: Ash.UUID.generate(), name: "shop"},
        action: :create,
        authorize?: false
      )

    {:ok, _installation} =
      Hosting.record_installation(
        %{item: "sms", version: "0.1.0", installed_by: "run:test:coder", project_ref: project.id},
        authorize?: false
      )

    names = project.id |> Sms.deliverables(project.owner_ref) |> Map.new(&{&1.name, &1.secret})
    %{project: project, token: names["SMS_TOKEN"]}
  end

  defp post(body, token) do
    :post
    |> conn("/sms/v1/messages", Jason.encode!(body))
    |> Plug.Conn.put_req_header("content-type", "application/json")
    |> Plug.Conn.put_req_header("authorization", "Bearer " <> token)
    |> Endpoint.call(Endpoint.init([]))
  end

  @tag scenario: "platform/FR-344/S2"
  test "a text with no provider is recorded only", %{project: project, token: token} do
    conn = post(%{"to" => "+15550100", "text" => "Your order is ready"}, token)

    assert conn.status == 202

    assert [row] = Hosting.list_mail_outcomes!(project.id, authorize?: false)
    assert row.channel == :sms
    assert row.outcome == :not_sent
    assert row.reason == "no SMS provider is connected"
    refute inspect(row) =~ "5550100"
  end

  @tag scenario: "platform/FR-344/S3"
  test "an empty phone is refused with the direction's reason", %{project: project, token: token} do
    conn = post(%{"to" => "", "text" => "Your order is ready"}, token)

    assert conn.status == 422
    assert conn.resp_body =~ "an SMS names no phone"
    assert Hosting.list_mail_outcomes!(project.id, authorize?: false) == []
  end

  test "a token that is not the project's is refused", %{project: project} do
    conn = post(%{"to" => "+15550100", "text" => "hi"}, "sms_nope")

    assert conn.status == 401
    assert Hosting.list_mail_outcomes!(project.id, authorize?: false) == []
  end
end

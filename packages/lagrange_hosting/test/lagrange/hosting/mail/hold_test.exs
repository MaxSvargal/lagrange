defmodule Lagrange.Hosting.Mail.HoldTest do
  @moduledoc "`sandbox/FR-1566`: mail over the month's cap is held, not refused."
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import Lagrange.Hosting.Test.MailCase

  alias Lagrange.Hosting
  alias Lagrange.Hosting.Mail.Release
  alias LagrangeTestKit.Clock

  @moduletag :capture_log

  setup context do
    Clock.freeze(~U[2026-12-29 12:00:00Z])
    start_gate(context, settings: [default_cap: 2])
    project = project()
    %{project: project, names: names(project)}
  end

  defp outcomes(project) do
    project.id
    |> Hosting.list_mail_outcomes!(authorize?: false)
    |> Enum.sort_by(& &1.id)
    |> Enum.map(& &1.outcome)
  end

  defp relayed do
    receive do
      {:relay, _from, [to], _raw} -> [to | relayed()]
    after
      50 -> []
    end
  end

  defp send_to(names, to), do: send_mail(names, to: "#{to}@example.test")

  @tag scenario: "sandbox/FR-1566/S1"
  test "the message over the cap is held and the application's send succeeds", ctx do
    assert {:ok, _} = send_to(ctx.names, "one")
    assert {:ok, _} = send_to(ctx.names, "two")
    assert {:ok, _} = send_to(ctx.names, "three")

    assert outcomes(ctx.project) == [:sent, :sent, :held]
    assert relayed() == ["one@example.test", "two@example.test"]
  end

  @tag scenario: "sandbox/FR-1566/S2"
  test "held mail leaves oldest first when the month turns", ctx do
    {:ok, _} = send_to(ctx.names, "one")
    {:ok, _} = send_to(ctx.names, "two")
    Clock.advance(60_000)
    {:ok, _} = send_to(ctx.names, "three")
    Clock.advance(60_000)
    {:ok, _} = send_to(ctx.names, "four")
    assert outcomes(ctx.project) == [:sent, :sent, :held, :held]
    assert relayed() == ["one@example.test", "two@example.test"]

    Clock.freeze(~U[2027-01-01 00:00:00Z])
    assert :ok = perform_job(Release, %{})

    assert outcomes(ctx.project) == [:sent, :sent, :sent, :sent]
    assert relayed() == ["three@example.test", "four@example.test"]
  end

  @tag scenario: "sandbox/FR-1566/S3"
  test "mail held for 7 days expires and never reaches the relay", ctx do
    {:ok, _} = send_to(ctx.names, "one")
    {:ok, _} = send_to(ctx.names, "two")
    Clock.freeze(~U[2026-12-20 12:00:00Z])
    {:ok, _} = send_to(ctx.names, "three")
    assert outcomes(ctx.project) == [:sent, :sent, :held]
    assert relayed() == ["one@example.test", "two@example.test"]

    Clock.freeze(~U[2026-12-27 12:00:00Z])
    assert :ok = perform_job(Release, %{})

    assert outcomes(ctx.project) == [:sent, :sent, :expired]
    assert relayed() == []

    assert [%{held_message: nil}] =
             Enum.filter(
               Hosting.list_mail_outcomes!(ctx.project.id, authorize?: false),
               &(&1.outcome == :expired)
             )
  end
end

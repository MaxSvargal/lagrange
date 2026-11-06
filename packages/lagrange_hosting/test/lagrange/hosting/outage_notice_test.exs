defmodule Lagrange.Hosting.OutageNoticeTest do
  @moduledoc """
  The notice that a site answers again reaches the operators once
  and does not stay firing.
  """
  use Lagrange.Platform.DataCase, async: true

  import Swoosh.TestAssertions

  alias Lagrange.Hosting.OutageNotice
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Observability.Workers.SweepNotices
  alias Lagrange.Resource.Effects.Testing

  @stack :outage_notice

  setup do
    Mechanism.install(:healthy, stack: @stack)
    {:ok, _operator} = Lagrange.Operators.create_operator("ops@example.com", authorize?: false)
    :ok
  end

  @tag subject: "Lagrange.Hosting.OutageNotice/back-notice-once"
  test "a recovery mails the back notice once, then the notice resolves" do
    record = provision()
    OutageNotice.failed(record, DateTime.add(DateTime.utc_now(), -31, :minute), "refused")
    OutageNotice.recovered(record)
    OutageNotice.recovered(record)
    Testing.run_effects()

    subject = "Alert firing: site.back: #{record.id}"
    assert_email_sent(subject: subject)
    refute_email_sent(subject: ^subject)

    SweepNotices.sweep(DateTime.utc_now())
    assert firing() == []
  end

  defp firing, do: Lagrange.Observability.firing_alerts!("site.back: ", authorize?: false)

  defp provision do
    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: Ash.UUID.generate(),
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        environment_ref: Ash.UUID.generate(),
        template_ref: "conformance-template",
        mechanism: @stack
      },
      authorize?: false
    )
    |> Ash.create!()
  end
end

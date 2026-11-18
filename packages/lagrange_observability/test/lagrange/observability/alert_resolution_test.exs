defmodule Lagrange.Observability.AlertResolutionTest do
  @moduledoc "An alert declares how it resolves, and the sweep resolves notices (`observability/FR-012`)."
  use Lagrange.Observability.DataCase, async: true

  import Swoosh.TestAssertions

  alias Lagrange.Observability.Workers.SweepNotices
  alias Lagrange.Resource.Effects.Testing

  setup do
    {:ok, _operator} = Lagrange.Operators.create_operator("ops@example.com", authorize?: false)
    :ok
  end

  @tag scenario: "observability/FR-012/S1"
  test "a notice whose notification went out resolves, and is not sent again" do
    alert = fire("notice.delivered", :notice)
    Testing.run_effects()
    assert_email_sent(&(&1.subject =~ "Alert firing: notice.delivered"))

    assert :ok = SweepNotices.sweep(DateTime.utc_now())
    Testing.run_effects()

    assert reload(alert).state == :resolved
    refute_email_sent()
  end

  @tag scenario: "observability/FR-012/S2"
  test "a notice whose notification is still pending stays firing" do
    alert = fire("notice.pending", :notice)

    assert :ok = SweepNotices.sweep(DateTime.utc_now())

    assert reload(alert).state == :firing
  end

  @tag scenario: "observability/FR-012/S3"
  test "a condition alert stays firing after its notification went out" do
    alert = fire("condition.delivered", :condition)
    Testing.run_effects()
    assert_email_sent(&(&1.subject =~ "Alert firing: condition.delivered"))

    assert :ok = SweepNotices.sweep(DateTime.utc_now())

    assert reload(alert).state == :firing
  end

  @tag subject: "Lagrange.Observability.Alert/fire-without-resolves-refused"
  test "a fire that does not say how it resolves is refused" do
    assert {:error, %Ash.Error.Invalid{} = error} =
             Lagrange.Observability.fire_alert(
               %{rule: "undeclared", fired_at: DateTime.utc_now()},
               authorize?: false
             )

    assert Exception.message(error) =~ "resolves"
  end

  @tag scenario: "observability/FR-013/S1"
  test "an empty prefix reads every firing alert" do
    alert = fire("platform.any", :condition)

    assert alert.id in Enum.map(
             Lagrange.Observability.firing_alerts!("", authorize?: false),
             & &1.id
           )
  end

  defp fire(rule, resolves) do
    Lagrange.Observability.fire_alert!(
      %{
        rule: "#{rule}.#{System.unique_integer([:positive])}",
        resolves: resolves,
        fired_at: DateTime.utc_now()
      },
      authorize?: false
    )
  end

  defp reload(alert), do: Ash.get!(Lagrange.Observability.Alert, alert.id, authorize?: false)
end

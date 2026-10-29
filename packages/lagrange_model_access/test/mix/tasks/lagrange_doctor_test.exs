defmodule Mix.Tasks.Lagrange.DoctorTest do
  use ExUnit.Case, async: true

  alias Lagrange.Metering.Changes.DeidentifyTenantRecords
  alias Mix.Tasks.Lagrange.Doctor

  @secret "doctor-secret-value-not-to-print-0123456789"

  setup do
    LagrangeTestKit.Shell.capture()

    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine.Roles.Model =>
        Keyword.put(
          Lagrange.Engine.Config.of(Lagrange.Engine.Roles.Model),
          :verify_at_boot?,
          false
        )
    })
  end

  defp lines do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines()]
    after
      0 -> []
    end
  end

  @tag scenario: "platform/FR-073/S1"
  test "a missing product and a missing kernel key each print a failing line naming the key" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:product, :identity_base_url])

    assert catch_exit(Doctor.run([])) == {:shutdown, 1}

    failing = Enum.filter(lines(), &String.starts_with?(&1, "fail "))
    assert Enum.any?(failing, &(&1 =~ ~r/^fail product .*config :lagrange_kernel, product:/))
    assert Enum.any?(failing, &(&1 =~ ~r/^fail identity_base_url .*:identity_base_url/))
    assert length(failing) == 2
  end

  @tag scenario: "platform/FR-073/S2"
  test "a healthy product prints an ok line per check and exits zero" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      ash_domains: Lagrange.Config.ash_domains(:lagrange_model_access)
    })

    assert :ok = Doctor.run([])

    printed = lines()
    assert Enum.all?(printed, &String.starts_with?(&1, "ok "))

    for check <-
          ~w(product identity_base_url identity_from queues Lagrange.Engine.Kernel.stop_grace),
        do: assert("ok #{check}" in printed)
  end

  @tag scenario: "platform/FR-068/S6"
  test "a key still under :lagrange_platform is read and warned about once" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:identity_from])

    LagrangeTestKit.Config.with_config(:lagrange_platform, %{
      identity_from: {"Old", "old@example.test"}
    })

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      ash_domains: Lagrange.Config.ash_domains(:lagrange_model_access)
    })

    assert :ok = Doctor.run([])

    printed = lines()
    assert "ok identity_from" in printed
    assert [warning] = Enum.filter(printed, &String.starts_with?(&1, "warn "))
    assert warning =~ ~r/^warn moved_keys .*:identity_from.*config :lagrange_kernel/
  end

  @tag subject: "Mix.Tasks.Lagrange.Doctor/skip-leaves-a-check-out"
  test "--skip leaves a failing check out and prints it as skipped" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:identity_base_url])

    assert :ok = Doctor.run(["--skip", "identity_base_url"])
    assert "skip identity_base_url" in lines()
  end

  @tag scenario: "platform/FR-073/S3"
  test "--json prints each check's name, status and fix, and no configuration value" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:identity_from])

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      DeidentifyTenantRecords => [key: @secret <> @secret]
    })

    assert catch_exit(Doctor.run(["--json"])) == {:shutdown, 1}

    [output] = lines()
    refute output =~ @secret
    results = JSON.decode!(output)

    assert Enum.all?(results, &(Map.keys(&1) |> Enum.sort() == ["check", "fix", "status"]))

    assert %{"status" => "fail", "fix" => fix} =
             Enum.find(results, &(&1["check"] == "identity_from"))

    assert fix =~ ":identity_from"

    assert %{"status" => "ok", "fix" => nil} =
             Enum.find(results, &(&1["check"] == "deidentification_key"))
  end
end

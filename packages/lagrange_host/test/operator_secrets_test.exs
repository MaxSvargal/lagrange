defmodule LagrangeHost.OperatorSecretsTest do
  @moduledoc "Which unset operator secret stops the boot and which only degrades it."
  use ExUnit.Case, async: true

  # guards: unstated -- an unset trace exporter leaves the platform booting, and the converge says what is lost

  @platform Path.join(LagrangeHost.package_roles(), "platform")

  defp defaults, do: YamlElixir.read_from_file!(Path.join(@platform, "defaults/main.yml"))

  defp consequences do
    @platform
    |> Path.join("tasks/release_env.yml")
    |> YamlElixir.read_from_file!()
    |> Enum.find(&(&1["name"] == "Operator-supplied secrets still missing"))
    |> get_in(["vars", "degraded_consequences"])
  end

  test "the trace exporter's endpoint and headers degrade the boot and do not stop it" do
    otel = ~w(OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_HEADERS)

    for name <- otel do
      assert name in defaults()["lagrange_operator_secrets_degraded"]
      refute name in defaults()["lagrange_operator_secrets_fatal"]
    end
  end

  test "each degrading secret has the sentence the converge prints when it is unset" do
    consequences = consequences()

    for name <- defaults()["lagrange_operator_secrets_degraded"] do
      assert consequences[name] =~ "the platform boots", "#{name} has no stated consequence"
    end
  end
end

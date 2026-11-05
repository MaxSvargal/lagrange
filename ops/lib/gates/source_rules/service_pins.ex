defmodule Ops.Gates.SourceRules.ServicePins do
  @moduledoc """
  `services.env` states the Garage pin once (`deployment/FR-053`): no package
  file writes a Garage version or the checksum `services.env` holds, so a
  product that walks this checkout's packages finds only readers of the pin.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @name "garage_pin_in_services_env"
  @globs ["packages/*/{lib,priv,test}/**/*.{ex,exs,yml,yaml,sh,j2,toml}"]
  @fixtures [
    "packages/lagrange_host/test/services_outdated_test.exs",
    "packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs"
  ]
  @literal ~S<garage_(?:version|sha256)\s*[:=]\s*["']?(?:v?\d|[0-9a-f]{40})>

  @impl true
  def rules, do: [rule(@name, &check/1)]

  defp check(root) do
    sha = sha(root)
    matcher = re(Regex.compile!(Enum.join([@literal | Enum.map(sha, &Regex.escape/1)], "|"), "i"))

    # The checksum is in the message so the source cache keys on it.
    message =
      "writes the Garage pin #{Enum.join(sha)}; read LAGRANGE_GARAGE_VERSION and " <>
        "LAGRANGE_GARAGE_SHA256 from services.env (`deployment/FR-053`)"

    forbids(@name, @globs, matcher, message, skip: @fixtures).check.(root)
  end

  defp sha(root) do
    with {:ok, text} <- File.read(Path.join(root, "services.env")),
         [_, sha] <- Regex.run(~r/^LAGRANGE_GARAGE_SHA256=(\S+)/m, text),
         do: [sha],
         else: (_ -> [])
  end
end

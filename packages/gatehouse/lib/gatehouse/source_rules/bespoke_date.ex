defmodule Gatehouse.SourceRules.BespokeDate do
  @moduledoc """
  A product's web layer prints a date through `LagrangeWeb.Format`, never
  `Calendar.strftime/3` by hand (`verification/FR-1339`). `source_rules:
  [bespoke_date: [sources:]]` names the globs scanned, by default every
  `*_web` app's `lib/`, or the project's `lib/*_web/`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @impl true
  def rules, do: rules(config())

  defp rules(config) do
    [
      forbids(
        "bespoke_date",
        config |> Keyword.get(:bespoke_date, []) |> Keyword.get_lazy(:sources, &sources/0),
        code(re(~r/Calendar\.strftime\(/)),
        "formats a date by hand; use LagrangeWeb.Format.date/1 or moment/1, one form in the person's language"
      )
    ]
  end

  defp sources do
    base =
      case Mix.Project.config()[:apps_path] do
        nil -> ["lib", "*_web"]
        apps_path -> [apps_path, "*_web", "lib"]
      end

    [Path.join(base ++ ["**", "*.ex"]), Path.join(base ++ ["**", "*.heex"])]
  end
end

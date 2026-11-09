if Code.ensure_loaded?(Gatehouse.SourceRules) do
  defmodule LagrangeTestKit.SourceRules.JourneyWaits do
    @moduledoc """
    A journey waits in the page, not in a host loop (`verification/FR-063`).
    The browser journey files and the support they `Code.require_file` hold
    no `Eventually` poll and no monotonic-deadline recursion.
    `source_rules: [journey_waits: [journeys:, allowed:, hint:]]` names the
    journey globs, the files that still wait on something the page cannot
    report with why, and the wait the message points to; without `journeys:`
    the rule checks nothing.
    """
    @moduledoc tier: :public

    @behaviour Gatehouse.SourceRules

    import Gatehouse.SourceRules, only: [config: 0, files: 2, rule: 2]

    @poll ~r/\bEventually\.\w+[!?]?\(|(?<![.\w:])(?:holds\?|value!|eventually|wait_until)\(/
    @deadline ~r/System\.monotonic_time\([^)]*\)\s*[-+<>]|[-<>]\s*System\.monotonic_time\(/
    @require ~r/Code\.require_file\(\s*"([^"]+)"/

    @impl true
    def rules, do: rules(config())

    @doc "The rules over the `source_rules:` section `config`."
    def rules(config) do
      own = Keyword.get(config, :journey_waits, [])

      case own[:journeys] do
        nil -> []
        journeys -> [rule("journey_waits", &check(&1, journeys, own))]
      end
    end

    defp check(root, journeys, own) do
      allowed = own |> Keyword.get(:allowed, %{}) |> Map.keys()

      message =
        "polls from the host; " <>
          Keyword.get(own, :hint, "wait in the page for what it shows, or on an event")

      for rel <- scanned(root, journeys) -- allowed,
          line = first_wait(Path.join(root, rel)),
          do: %{file: rel, line: line, message: message}
    end

    defp scanned(root, globs) do
      journeys = files(root, globs)

      supports =
        for rel <- journeys,
            [_, target] <- Regex.scan(@require, File.read!(Path.join(root, rel))),
            resolved =
              rel
              |> Path.dirname()
              |> Path.join(target)
              |> Path.expand("/")
              |> Path.relative_to("/"),
            File.regular?(Path.join(root, resolved)),
            do: resolved

      Enum.uniq(journeys ++ supports)
    end

    defp first_wait(path) do
      path
      |> File.read!()
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.find_value(fn {text, number} ->
        if !String.starts_with?(String.trim_leading(text), "#") and
             (Regex.match?(@poll, text) or Regex.match?(@deadline, text)),
           do: number
      end)
    end
  end
end

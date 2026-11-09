if Code.ensure_loaded?(Gatehouse.SourceRules) do
  defmodule LagrangeTestKit.SourceRules.FormRecovery do
    @moduledoc """
    A LiveView form a person types into survives a reconnect
    (`deployment/FR-070/S2`): its text inputs are under the `.Draft` hook
    (`LagrangeWeb.Shell.Draft`), or it carries an `id` and a `phx-change`, or
    it says `phx-auto-recover` itself. `source_rules: [form_recovery:
    [sources:]]` names the globs scanned, by default every umbrella app's
    `lib/`, or the project's own.
    """
    @moduledoc tier: :public

    @behaviour Gatehouse.SourceRules

    import Gatehouse.SourceRules

    @attrs "((?:[^>{}]|\\{[^{}]*(?:\\{[^{}]*\\}[^{}]*)*\\})*)>"
    @open Regex.compile!("<(\\.form|form)\\b" <> @attrs, "s")
    @input Regex.compile!("<(\\.?textarea|\\.input|input)\\b" <> @attrs, "s")
    @live ~r/\sphx-(?:submit|change)=/
    @not_text ~r/\stype="(?:hidden|checkbox|radio|select|file|submit|button)"/
    @kept ~r/Draft\.|_draft\(|data-draft-key/

    @impl true
    def rules, do: rules(config())

    @doc "The rules over the `source_rules:` section `config`."
    def rules(config) do
      [
        forbids(
          "form_recovery",
          config |> Keyword.get(:form_recovery, []) |> Keyword.get_lazy(:sources, &sources/0),
          &unrecoverable/1,
          "a LiveView form with a text input loses what was typed on a reconnect; put the input under LagrangeWeb.Shell.Draft, give the form an `id` and a `phx-change`, or mark it `phx-auto-recover`"
        )
      ]
    end

    defp sources do
      base =
        case Mix.Project.config()[:apps_path] do
          nil -> ["lib"]
          apps_path -> [apps_path, "*", "lib"]
        end

      [Path.join(base ++ ["**", "*.ex"]), Path.join(base ++ ["**", "*.heex"])]
    end

    defp unrecoverable(source) do
      if String.contains?(source, "defmodule Mix.Tasks."),
        do: [],
        else: unrecoverable_forms(source)
    end

    defp unrecoverable_forms(source) do
      for [{start, length}, {tag_start, tag_length}, {attrs_start, attrs_length}] <-
            Regex.scan(@open, source, return: :index),
          attrs = binary_part(source, attrs_start, attrs_length),
          Regex.match?(@live, attrs),
          not recovers?(attrs),
          unkept_input?(body(source, start + length, binary_part(source, tag_start, tag_length))),
          do: line_of(source, start)
    end

    defp recovers?(attrs),
      do:
        String.contains?(attrs, "phx-auto-recover") or
          (Regex.match?(~r/\sid=/, attrs) and String.contains?(attrs, "phx-change="))

    defp body(source, from, tag) do
      rest = binary_part(source, from, byte_size(source) - from)

      case :binary.match(rest, "</#{tag}>") do
        {at, _} -> binary_part(rest, 0, at)
        :nomatch -> rest
      end
    end

    defp unkept_input?(body) do
      Enum.any?(Regex.scan(@input, body), fn [_, _, attrs] ->
        not Regex.match?(@not_text, attrs) and not Regex.match?(@kept, attrs)
      end)
    end

    defp line_of(source, offset),
      do: source |> binary_part(0, offset) |> String.split("\n") |> length()
  end
end

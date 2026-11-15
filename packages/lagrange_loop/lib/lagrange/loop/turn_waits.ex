defmodule Lagrange.Loop.TurnWaits do
  @moduledoc """
  A turn's adherence to the wait rules (`coding-loop/FR-484`), read from the
  rules file of the `PreToolUse` hook (`coding-loop/FR-481`,
  `priv/hooks/turn-waits.rules`): `refused_waits`, the tool results the hook
  refused, and `polls`, the Bash calls whose command matches a wait rule
  (`sleep`, `until`, `while-true`, `follow`) and whose result is not a refusal.
  The command is matched the way the hook matches it: quoted strings are
  stripped first.
  """
  @moduledoc tier: :internal

  @waits ~w(sleep until while-true follow)

  @rules_file Path.expand("../../../priv/hooks/turn-waits.rules", __DIR__)
  @external_resource @rules_file

  @rules for line <- File.read!(@rules_file) |> String.split("\n"),
             line != "",
             not String.starts_with?(line, "#"),
             [name, regex, _instead] <- [String.split(line, "\t")],
             name in @waits,
             do: {name, regex}

  # The hook's stderr line, at the start of the result or after the CLI's
  # hook-error prefix that ends in ": ".
  @refusal ~r/(\A|: )turn-waits: [\w-]+ refused\./

  @doc "The wait rules, as `{name, ERE}`, in the rules file's order."
  @spec rules() :: [{String.t(), String.t()}]
  def rules, do: @rules

  @doc "`%{refused_waits: n, polls: n}` for the stream events of one turn."
  @spec counts([map()]) :: %{refused_waits: non_neg_integer(), polls: non_neg_integer()}
  def counts(events) do
    refused =
      for %{"type" => "user", "message" => %{"content" => [_ | _] = content}} <- events,
          %{"type" => "tool_result"} = result <- content,
          refusal?(result),
          uniq: true,
          do: result["tool_use_id"]

    bash =
      for %{"type" => "assistant", "message" => %{"content" => [_ | _] = content}} <- events,
          %{"type" => "tool_use", "name" => "Bash", "input" => %{"command" => command}} = use <-
            content,
          is_binary(command),
          uniq: true,
          do: {use["id"], command}

    %{
      refused_waits: length(refused),
      polls: Enum.count(bash, fn {id, command} -> id not in refused and wait?(command) end)
    }
  end

  @doc "Whether `command` matches a wait rule once its quoted strings are stripped."
  @spec wait?(String.t()) :: boolean()
  def wait?(command) do
    bare = strip(command)
    Enum.any?(@rules, fn {_name, regex} -> Regex.match?(compiled(regex), bare) end)
  end

  defp compiled(regex), do: Regex.compile!(regex, "m")

  defp strip(command),
    do:
      command
      |> String.replace(~r/'[^']*'/, "")
      |> String.replace(~r/"([^"\\]|\\.)*"/, "")

  defp refusal?(%{"content" => text}) when is_binary(text), do: text =~ @refusal

  defp refusal?(%{"content" => blocks}) when is_list(blocks),
    do: Enum.any?(blocks, &(is_binary(&1["text"]) and &1["text"] =~ @refusal))

  defp refusal?(_result), do: false
end

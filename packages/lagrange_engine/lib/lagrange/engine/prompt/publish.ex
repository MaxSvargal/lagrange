defmodule Lagrange.Engine.Prompt.Publish do
  @moduledoc """
  What refuses a prompt version at publish (`agents/FR-280`), before any version is written:

    * a subject no version is set on (`Lagrange.Engine.Prompt.Subject`);
    * an identity missing where the subject has one, given where it has
      none, or using a variable: it is the same for every call;
    * a call the subject lacks, or one of its calls left out;
    * a method that fails to parse, uses a variable its call does not
      declare, or does not place each required slot exactly once
      (`Lagrange.Engine.Roles.Method.check/3`, the check a shipped method
      passes when it compiles);
    * the composition rule (`design/021-FR-040`, `design/FR-310/S2`): a
      named method repeats no line of a partial, which reaches it anyway; a
      partial repeats no line of a named method, and the preamble says
      nothing about how to design.

  Pure, so the admin's form and `mix lagrange.config.import` call it before
  publishing.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Prompt.Subject
  alias Lagrange.Engine.Prompt.Template
  alias Lagrange.Engine.Roles.Method

  @sentence_length 40

  @design_words ~w(tailwind token colour color typeface typography font layout
                   markup stylesheet css spacing <head> class)

  @doc "The problems with a version of `subject`, each `{field, message}`."
  @spec problems(String.t(), String.t() | nil, map()) :: [{atom(), String.t()}]
  def problems(subject, identity, methods) do
    case Subject.declaration(subject) do
      {:error, reason} ->
        [{:subject, reason}]

      {:ok, declaration} ->
        methods = Map.new(methods || %{}, fn {call, text} -> {to_string(call), text} end)

        identity_problems(declaration, identity) ++
          call_problems(declaration, methods) ++
          Enum.flat_map(methods, &method_problems(&1, declaration)) ++
          composition_problems(subject, methods)
    end
  end

  defp identity_problems(%{identity?: false}, identity) do
    if blank?(identity), do: [], else: [{:identity, "a partial has no identity"}]
  end

  defp identity_problems(%{identity?: true}, identity) do
    with false <- blank?(identity),
         {:ok, template} <- Template.parse(identity),
         [] <- Template.variables(template) do
      []
    else
      true ->
        [{:identity, "is required"}]

      {:error, reason} ->
        [{:identity, "does not parse: #{reason}"}]

      variables ->
        [
          {:identity,
           "uses #{Enum.map_join(variables, ", ", &"`#{&1}`")}; it is the same " <>
             "for every call, so it uses no variable"}
        ]
    end
  end

  defp call_problems(%{calls: calls}, methods) do
    missing = Map.keys(calls) -- Map.keys(methods)
    unknown = Map.keys(methods) -- Map.keys(calls)

    Enum.map(Enum.sort(missing), &{:methods, "has no method for the call `#{&1}`"}) ++
      Enum.map(Enum.sort(unknown), &{:methods, "names `#{&1}`, which is not a call of it"})
  end

  defp method_problems({call, text}, %{calls: calls}) do
    with {:ok, rules} <- Map.fetch(calls, call),
         {:text, true} <- {:text, is_binary(text)},
         {:ok, template} <- Template.parse(text),
         :ok <- Method.check(template, rules.variables, rules.slots) do
      []
    else
      :error -> []
      {:text, false} -> [{:methods, "the call `#{call}` is not text"}]
      {:error, reason} -> [{:methods, "the call `#{call}` #{reason}"}]
    end
  end

  defp composition_problems(subject, %{"method" => text}) when is_binary(text) do
    if Subject.named_method?(subject) do
      root = Subject.method_root()

      for shared <- Subject.partials(),
          line <- repeated(text, Subject.shipped(shared).methods["partial"]) do
        {:methods, "#{subject} repeats #{shared}, which every #{root} is sent: #{inspect(line)}"}
      end
    else
      []
    end
  end

  defp composition_problems("partial." <> _ = subject, %{"partial" => text})
       when is_binary(text) do
    design =
      if subject == "partial.platform.preamble" do
        case words(text) -- (words(text) -- @design_words) do
          [] -> []
          found -> [{:methods, "the preamble says how to design (#{Enum.join(found, ", ")})"}]
        end
      else
        []
      end

    methods =
      for named <- Subject.named_methods(),
          line <- repeated(text, Subject.shipped(named).methods["method"]) do
        {:methods, "#{subject} repeats #{named}'s method: #{inspect(line)}"}
      end

    design ++ methods
  end

  defp composition_problems(_subject, _methods), do: []

  defp repeated(text, source) do
    for line <- String.split(source, "\n"),
        line = String.trim(line),
        String.length(line) >= @sentence_length,
        String.contains?(text, line),
        do: line
  end

  defp words(text),
    do: text |> String.downcase() |> String.split(~r/[^a-z<>]+/, trim: true) |> Enum.uniq()

  defp blank?(text), do: not is_binary(text) or String.trim(text) == ""
end

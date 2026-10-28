defmodule Gatehouse.Registries.EnvVars do
  @moduledoc """
  Runtime environment variables (`testing/FR-307`): declared by the env
  template, used by literal `System` reads in `runtime:` files. A variable
  only CI sets is listed in `ci_env:` instead of the template.

  Settings: `template:` (no template, no check), `runtime:` (default
  `config/runtime.exs`) and `ci_env:`.
  """
  @behaviour Gatehouse.Registries

  alias Gatehouse.Registries
  alias Gatehouse.Registries.Source

  @reads [:get_env, :fetch_env, :fetch_env!]
  @line ~r/^\s*(?:export\s+)?#?\s*([A-Z][A-Z0-9_]*)=/

  @impl true
  def name, do: "env"

  @impl true
  def words, do: {"listed in the template", "read"}

  @impl true
  def declared(context) do
    with template when is_binary(template) <- Keyword.get(context.settings, :template),
         {:ok, text} <- File.read(Path.join(context.root, template)) do
      Registries.group(
        for {line, n} <- text |> String.split("\n") |> Enum.with_index(1),
            [_, name] <- [Regex.run(@line, line)],
            do: {name, Registries.at(template, n, context)}
      )
    else
      _ -> %{}
    end
  end

  @impl true
  def used(context) do
    ci_env = Keyword.get(context.settings, :ci_env, [])
    runtime = Keyword.get(context.settings, :runtime, ["config/runtime.exs"])

    if Keyword.get(context.settings, :template) do
      Registries.group(
        for {file, facts} <- Source.files(context.root, runtime),
            {_, System, fun, [name | _], line} <- facts.calls,
            fun in @reads,
            name not in ci_env,
            do:
              {if(is_binary(name), do: name, else: :dynamic), Registries.at(file, line, context)}
      )
    else
      %{}
    end
  end
end

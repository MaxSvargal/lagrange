defmodule Lagrange.Loop.PrepareSigns do
  @moduledoc """
  The `loop: [prepare:]` a product's signs call for, which `mix
  lagrange.loop setup` prints (`coding-loop/FR-654`): `assets.build` for
  each project, the root or an umbrella app under `apps/`, with an
  `assets/` directory and an `assets.build` alias in its `mix.exs`.
  """

  @doc "The proposed `prepare:` of the product at `root`, `nil` when it sets one or none is due."
  @spec proposal(Path.t()) :: [[String.t()]] | nil
  def proposal(root) do
    commands =
      if assets_build?(root),
        do: [["assets.build"]],
        else:
          for(
            app <- [root, "apps", "*"] |> Path.join() |> Path.wildcard() |> Enum.sort(),
            assets_build?(app),
            do: ["cmd", "--app", Path.basename(app), "mix", "assets.build"]
          )

    if commands != [] and not written?(root), do: commands
  end

  @doc "The line `setup` prints for `proposal/1`, `nil` when there is none."
  @spec line(Path.t()) :: String.t() | nil
  def line(root) do
    if commands = proposal(root),
      do:
        "slot preparation: add to loop: in .gatehouse.exs: prepare: #{inspect(commands)} (assets/ and an assets.build alias)"
  end

  defp assets_build?(project) do
    mix = Path.join(project, "mix.exs")

    File.dir?(Path.join(project, "assets")) and File.regular?(mix) and
      case Code.string_to_quoted(File.read!(mix)) do
        {:ok, ast} -> ast |> Macro.prewalk(false, &alias_key/2) |> elem(1)
        {:error, _} -> false
      end
  end

  defp alias_key({:"assets.build", _} = node, _found), do: {node, true}
  defp alias_key(node, found), do: {node, found}

  defp written?(root) do
    with {:ok, text} <- File.read(Gatehouse.Config.path(root)),
         {:ok, quoted} <- Code.string_to_quoted(text) do
      {_, written} =
        Macro.prewalk(quoted, false, fn
          {:loop, section} = node, acc when is_list(section) ->
            {node, acc or Keyword.has_key?(section, :prepare)}

          node, acc ->
            {node, acc}
        end)

      written
    else
      _ -> false
    end
  end
end

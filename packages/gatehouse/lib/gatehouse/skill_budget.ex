defmodule Gatehouse.SkillBudget do
  @moduledoc """
  The word count of model-invoked descriptions is advisory. The router
  skill names every user-invoked skill and is user-invoked itself.

  The `skill_budget:` section of `.gatehouse.exs`: `ceiling:` (words),
  `router:` (the router's `SKILL.md`; no router, no router findings),
  `dirs:` (skill directories) and `marketplaces:` (names in
  `.claude/settings.local.json`'s `extraKnownMarketplaces` whose
  `plugin/skills` count too).
  """
  @moduledoc tier: :public
  @behaviour Gatehouse.Check

  alias Gatehouse.Config

  @settings [ceiling: 560, router: nil, dirs: [".claude/skills"], marketplaces: []]

  @doc "The `skill_budget:` section of the project at `root`, with its defaults."
  def settings(root \\ Config.root()),
    do: :skill_budget |> Config.section(root) |> Keyword.validate!(@settings)

  @doc "The word reference for model-invoked skill descriptions."
  def ceiling(root \\ Config.root()), do: settings(root)[:ceiling]

  @impl true
  def findings(root) do
    settings = settings(root)
    skills = Enum.flat_map(skill_dirs(root, settings), &inventory/1)
    {model, user} = Enum.split_with(skills, &(&1.invocation == :model))
    budget(model, settings[:ceiling]) ++ router(root, settings[:router], user)
  end

  defp budget(model, ceiling) do
    loaded = model |> Enum.map(& &1.words) |> Enum.sum()

    if loaded > ceiling do
      top =
        model
        |> Enum.sort_by(& &1.words, :desc)
        |> Enum.map_join(", ", &"#{&1.name} #{&1.words}")

      size =
        finding(nil, "model-invoked descriptions total #{loaded} words, past #{ceiling}: #{top}")

      [%{size | advisory: true}]
    else
      []
    end
  end

  defp router(_root, nil, _user), do: []

  defp router(root, path, user) do
    text = File.read!(Path.join(root, path))
    name = path |> Path.dirname() |> Path.basename()

    unlisted =
      for skill <- user,
          skill.name != name,
          not String.contains?(text, skill.name),
          do:
            finding(
              Path.relative_to(skill.file, root),
              "user-invoked skill #{skill.name} is not named by #{path}"
            )

    typed =
      if Regex.match?(~r/^disable-model-invocation: true$/m, text),
        do: [],
        else: [
          finding(path, "the router is model-invoked; give it disable-model-invocation: true")
        ]

    unlisted ++ typed
  end

  @doc "Each skill under `dir` as `%{name:, file:, words:, invocation:}`."
  def inventory(dir) do
    for file <- dir |> Path.join("*/SKILL.md") |> Path.wildcard() |> Enum.sort(),
        [_, head] <- [Regex.run(~r/\A---\n(.*?)\n---/s, File.read!(file))],
        [_, description] <- [Regex.run(~r/^description:\s*(.*?)(?=\n[a-zA-Z_-]+:|\z)/sm, head)] do
      %{
        name: file |> Path.dirname() |> Path.basename(),
        file: file,
        words: description |> String.split() |> length(),
        invocation:
          if(Regex.match?(~r/^disable-model-invocation:\s*true\s*$/m, head),
            do: :user,
            else: :model
          )
      }
    end
  end

  defp skill_dirs(root, settings) do
    known =
      with {:ok, text} <- File.read(Path.join(root, ".claude/settings.local.json")),
           {:ok, %{"extraKnownMarketplaces" => known}} <- JSON.decode(text) do
        known
      else
        _ -> %{}
      end

    plugins =
      for name <- settings[:marketplaces],
          %{"source" => %{"path" => path}} <- [known[name]],
          dir = Path.join(path, "plugin/skills"),
          File.dir?(dir),
          do: dir

    Enum.map(settings[:dirs], &Path.join(root, &1)) ++ plugins
  end

  defp finding(file, message),
    do: %Gatehouse.Finding{rule: "skill_budget", file: file, message: message}
end

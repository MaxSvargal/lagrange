defmodule Gatehouse.SourceRules.UiReachability do
  @moduledoc """
  Every Ash action of a product is called from a screen or listed, every
  LiveView route is reachable, every task is listed (`verification/FR-9162`
  to `verification/FR-9165`). A product turns it on by naming this module in
  `source_rules: [modules:]` with a `source_rules: [ui_reachability:]`
  section: `routers:` (required), `exemptions:` (the directory of the `*.txt`
  rows, `config/ui_reachability`), `navigation:` (paths, or `{m, f, a}`
  returning them), `release:` (the module whose functions are tasks),
  `excluded:` (route prefixes that are no screen) and `app:` (the project's
  app). The domains are the app's `:ash_domains`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  alias Gatehouse.UiReachability
  alias Gatehouse.UiReachability.Calls

  @exemptions "config/ui_reachability"
  @changes "openspec/changes"

  @impl true
  def rules, do: [Gatehouse.SourceRules.rule("ui_reachability", &check/1)]

  @doc "The findings over `root`; none when `.gatehouse.exs` has no `ui_reachability:` section."
  def check(root) do
    case Gatehouse.SourceRules.config()[:ui_reachability] do
      nil ->
        []

      config ->
        app = config[:app] || Mix.Project.config()[:app]
        beams = Calls.ebin_beams(Application.app_dir(app, "ebin"))
        findings(root, config, beams, Application.get_env(app, :ash_domains, []))
    end
  end

  @doc false
  def findings(root, config, beams, domains) do
    dir = config[:exemptions] || @exemptions

    result =
      UiReachability.check(%{
        beams: beams,
        domains: domains,
        routers: Keyword.fetch!(config, :routers),
        navigation: navigation(config[:navigation]),
        release: config[:release],
        rows: rows(root, dir),
        base_rows: base_rows(root, dir),
        change_ids: change_ids(root),
        excluded: config[:excluded] || []
      })

    for(f <- result.findings, do: %{file: f.file || dir, line: f.line, message: f.message}) ++
      for note <- result.notes, do: Map.put(note, :report, true)
  end

  defp navigation({module, function, args}), do: apply(module, function, args)
  defp navigation(paths), do: List.wrap(paths)

  defp rows(root, dir) do
    for path <- Path.wildcard(Path.join([root, dir, "*.txt"])),
        do: {Path.relative_to(path, root), File.read!(path)}
  end

  # The base's rows as one text, so a row moved between files is no new debt; `nil` when the base has none.
  defp base_rows(root, dir) do
    base = Gatehouse.Config.get(:base, "main", root)

    with {out, 0} <- git(root, ["ls-tree", "--name-only", base, dir <> "/"]),
         [_ | _] = files <-
           for(
             file <- String.split(out, "\n", trim: true),
             String.ends_with?(file, ".txt"),
             do: file
           ) do
      Enum.map_join(files, "\n", fn file ->
        case git(root, ["show", "#{base}:#{file}"]) do
          {text, 0} -> text
          _missing -> ""
        end
      end)
    else
      _none -> nil
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp change_ids(root) do
    dir = Path.join(root, @changes)

    for name <- if(File.dir?(dir), do: File.ls!(dir), else: []),
        name != "archive",
        File.dir?(Path.join(dir, name)),
        do: name
  end
end

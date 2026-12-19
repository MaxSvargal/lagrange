defmodule Lagrange.Loop.RenderedSkill do
  @moduledoc """
  Renders a role's skill (`coding-loop/FR-144`) from its one source, the
  skill directory the gatehouse-openspec package ships
  (`coding-loop/FR-128`), into the format each harness kind reads
  (`coding-loop/FR-189`, design D8): `claude_cli` reads
  `.claude/skills/<name>/` in the worktree, `codex_cli` the `AGENTS.md` of the
  provider's config directory (`CODEX_HOME`), `cursor_cli`
  `.cursor/rules/<name>.mdc` in the worktree, and `api` takes the skill text
  as the head of its system prompt. A file in the worktree is named in the
  worktree's `info/exclude`, so the change's tracked files never hold it. A
  rendered file is written again only when the source's hash differs from
  the one it was rendered from, which its stamp names. The record names the
  skill, the source SHA-256 (`Lagrange.Loop.Skills.hash/1`) and the rendered
  text's SHA-256, for the session's first run event.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Git, Skills}

  @type rendered :: %{required(String.t()) => String.t() | boolean() | nil}

  @doc """
  Renders the skill in `source` (a directory holding `SKILL.md`) for `kind`.
  Options: `:worktree` (for the kinds that read it there) and `:config_dir`
  (the provider's, for `codex_cli`). Answers the record and, for `api`, the
  text under `"system_head"`.
  """
  @spec render(atom(), Path.t(), keyword()) :: {:ok, rendered()} | {:error, String.t()}
  def render(kind, source, opts \\ []) do
    name = Path.basename(source)
    skill = Path.join(source, "SKILL.md")

    if File.regular?(skill) do
      hash = Skills.hash(source)
      do_render(kind, name, source, hash, File.read!(skill), opts)
    else
      {:error, "the skill source #{source} holds no SKILL.md"}
    end
  end

  defp do_render(:claude_cli, name, source, hash, _text, opts) do
    wt = Keyword.fetch!(opts, :worktree)
    rel = Path.join([".claude", "skills", name])
    target = Path.join(wt, rel)
    stamp = Path.join(target, ".source-sha256")

    written =
      if File.read(stamp) == {:ok, hash} do
        false
      else
        File.rm_rf!(target)
        File.mkdir_p!(Path.dirname(target))
        File.cp_r!(source, target)
        File.write!(stamp, hash)
        true
      end

    exclude!(wt, "/" <> rel <> "/")
    {:ok, record(name, hash, Skills.hash(target), target, written)}
  end

  defp do_render(:cursor_cli, name, _source, hash, text, opts) do
    wt = Keyword.fetch!(opts, :worktree)
    rel = Path.join([".cursor", "rules", name <> ".mdc"])
    body = stamped(hash, "---\ndescription: #{name}\nalwaysApply: true\n---\n" <> body_of(text))
    {written, rendered} = write_stamped(Path.join(wt, rel), hash, body)
    exclude!(wt, "/" <> rel)
    {:ok, record(name, hash, rendered, Path.join(wt, rel), written)}
  end

  defp do_render(:codex_cli, name, _source, hash, text, opts) do
    dir = Keyword.fetch!(opts, :config_dir)
    path = Path.join(dir, "AGENTS.md")
    {written, rendered} = write_stamped(path, hash, stamped(hash, body_of(text)))
    {:ok, record(name, hash, rendered, path, written)}
  end

  defp do_render(:api, name, _source, hash, text, _opts) do
    head = body_of(text)
    {:ok, Map.put(record(name, hash, sha(head), nil, false), "system_head", head)}
  end

  defp do_render(kind, _name, _source, _hash, _text, _opts),
    do: {:error, "no skill format for the kind #{inspect(kind)}"}

  @doc "The `api` kind's system prompt: the skill's text, then the turn's own."
  @spec system(rendered(), String.t()) :: String.t()
  def system(%{"system_head" => head}, system), do: head <> "\n\n" <> system

  @doc "The run event fields of a rendered skill (design D8)."
  @spec event(rendered()) :: map()
  def event(record), do: Map.take(record, ["skill", "source_sha256", "rendered_sha256"])

  defp record(name, hash, rendered, path, written),
    do: %{
      "skill" => name,
      "source_sha256" => hash,
      "rendered_sha256" => rendered,
      "path" => path,
      "written" => written
    }

  # The skill's text without its front matter.
  defp body_of("---\n" <> rest) do
    case String.split(rest, "\n---\n", parts: 2) do
      [_front, body] -> body
      _ -> rest
    end
  end

  defp body_of(text), do: text

  defp stamped(hash, body),
    do: "<!-- rendered from source sha256 #{hash}; never edit -->\n" <> body

  defp write_stamped(path, hash, body) do
    case File.read(path) do
      {:ok, old} ->
        if String.contains?(first_line(old), hash),
          do: {false, sha(old)},
          else: write!(path, body)

      _ ->
        write!(path, body)
    end
  end

  defp first_line(text), do: text |> String.split("\n", parts: 2) |> hd()

  defp write!(path, body) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    {true, sha(body)}
  end

  defp sha(text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)

  defp exclude!(wt, line) do
    file =
      Path.expand(Git.run!(wt, ["rev-parse", "--git-path", "info/exclude"]) |> String.trim(), wt)

    old = if File.regular?(file), do: File.read!(file), else: ""

    unless line in String.split(old, "\n") do
      File.mkdir_p!(Path.dirname(file))
      sep = if old == "" or String.ends_with?(old, "\n"), do: "", else: "\n"
      File.write!(file, old <> sep <> line <> "\n")
    end
  end
end

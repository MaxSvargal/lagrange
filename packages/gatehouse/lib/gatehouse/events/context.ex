defmodule Gatehouse.Events.Context do
  @moduledoc """
  The lane context of an event (`Gatehouse.Events.context/2`): the keys
  read from `GATEHOUSE_*`, the lane context file and git.
  """
  @moduledoc tier: :internal

  @lane_file "gatehouse-lane.json"
  @keys ~w(lane change task requirement actor model effort session)
  @actors ~w(person orchestrator steward subagent loop unknown)

  @doc false
  @spec lane_file(Path.t()) :: Path.t() | nil
  def lane_file(root) do
    case git(root, ~w(rev-parse --absolute-git-dir)) do
      {:ok, dir} -> Path.join(dir, @lane_file)
      :error -> nil
    end
  end

  @doc false
  @spec write_context(Path.t(), [String.t()]) :: Path.t()
  def write_context(root, args) do
    strict = [
      change: :string,
      task: :string,
      requirement: :string,
      actor: :string,
      model: :string,
      effort: :string,
      session: :string
    ]

    opts =
      case OptionParser.parse(args, strict: strict) do
        {opts, [], []} ->
          opts

        _ ->
          raise ArgumentError,
                "lane context: expected --change, --task, --actor, --model, --effort"
      end

    path = lane_file(root) || raise ArgumentError, "lane context: #{root} is not in git"
    File.write!(path, JSON.encode!(Map.new(opts, fn {k, v} -> {Atom.to_string(k), v} end)))
    path
  end

  @doc false
  @spec context(Path.t(), %{String.t() => String.t()}) :: %{String.t() => term()}
  def context(root, env) do
    from_env =
      for key <- @keys,
          value = present(env["GATEHOUSE_" <> String.upcase(key)]),
          into: %{},
          do: {key, value}

    from_file = Map.take(read_lane_file(root), @keys)
    from_git = %{"lane" => branch(root)}
    merged = from_git |> Map.merge(from_file) |> Map.merge(from_env)

    {actor, inferred?} =
      case merged["actor"] do
        nil -> {if(env["CLAUDECODE"] == "1", do: "orchestrator", else: "person"), true}
        actor when actor in @actors -> {actor, false}
        "agent" -> {if(env["GATEHOUSE_LOOP"] == "1", do: "loop", else: "subagent"), false}
        "runner" -> {"loop", false}
        _other -> {"unknown", false}
      end

    ctx =
      cond do
        from_env != %{} -> "env"
        from_file != %{} -> "lane"
        inferred? -> "inferred"
        true -> "git"
      end

    @keys
    |> Map.new(&{&1, merged[&1]})
    |> Map.merge(%{"actor" => actor, "ctx" => ctx, "repo" => repo(root), "sha" => head(root)})
    |> Map.update!("session", &(&1 || present(env["LAGRANGE_SESSION_ID"])))
  end

  defp read_lane_file(root) do
    with path when is_binary(path) <- lane_file(root),
         {:ok, text} <- File.read(path),
         {:ok, %{} = map} <- JSON.decode(text) do
      for {k, v} <- map, is_binary(v) and v != "", into: %{}, do: {k, v}
    else
      _ -> %{}
    end
  end

  defp branch(root) do
    case git(root, ~w(symbolic-ref --short -q HEAD)) do
      {:ok, branch} -> branch
      :error -> nil
    end
  end

  defp head(root) do
    case git(root, ~w(rev-parse HEAD)) do
      {:ok, sha} -> sha
      :error -> nil
    end
  end

  defp repo(root) do
    configured =
      try do
        Gatehouse.Config.get(:repo, nil, root)
      rescue
        _ -> nil
      end

    configured || main_checkout(root)
  end

  defp main_checkout(root) do
    case git(root, ~w(rev-parse --git-common-dir)) do
      {:ok, dir} ->
        common = Path.expand(dir, root)

        if Path.basename(common) == ".git",
          do: common |> Path.dirname() |> Path.basename(),
          else: Path.basename(common, ".git")

      :error ->
        nil
    end
  end

  defp present(value) when value in [nil, ""], do: nil
  defp present(value), do: value

  @doc false
  def git(root, args) do
    case System.cmd(Gatehouse.Executable.command("git"), args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  rescue
    _ -> :error
  end
end

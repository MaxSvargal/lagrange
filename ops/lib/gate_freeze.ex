defmodule Ops.GateFreeze do
  @moduledoc """
  The step freeze (`verification/FR-1175`): `ops/baselines/gate_steps.tsv`
  holds one row per step of `Ops.Gates.list/1`, and while
  `end-every-gate-warning` is open a diff adds no more step names than it
  removes, unless an open change's `gate_incident:` cites each surplus
  name with a log that names a host, a commit and a time.
  """

  alias Gatehouse.OpenSpec.Metadata

  @path "ops/baselines/gate_steps.tsv"
  @freeze "openspec/changes/end-every-gate-warning"
  @gates [:precommit, :prepush, :openspec_check, :live]
  @header "# One row per gate step of Ops.Gates.list/1 (verification/FR-1175): gate<TAB>step.\n"

  @type row :: {String.t(), String.t()}

  @doc "The step list's path under the root."
  @spec path() :: String.t()
  def path, do: @path

  @doc "The `{gate, step}` rows `Ops.Gates.list/1` returns today."
  @spec listed() :: [row()]
  def listed do
    for gate <- @gates,
        name <- gate |> Ops.Gates.list() |> Enum.map(& &1.name) |> Enum.uniq(),
        do: {Atom.to_string(gate), name}
  end

  @doc "The file text for `rows`."
  @spec render([row()]) :: String.t()
  def render(rows),
    do: @header <> Enum.map_join(rows, "", fn {gate, step} -> "#{gate}\t#{step}\n" end)

  @doc "The rows of a step list's text."
  @spec read(String.t()) :: [row()]
  def read(text) do
    for line <- String.split(text, "\n"),
        line != "",
        not String.starts_with?(line, "#"),
        [gate, step] <- [String.split(line, "\t", parts: 2)],
        do: {gate, String.trim(step)}
  end

  @doc """
  The freeze's findings for the tree at `root` whose gates list `rows`,
  against the fork of `base` (`Gatehouse.Base.ref/1` when nil).
  """
  @spec findings(Path.t(), [row()], String.t() | nil) :: [String.t()]
  def findings(root, rows, base \\ nil) do
    file = Path.join(root, @path)
    recorded = if File.regular?(file), do: read(File.read!(file)), else: []

    drift(rows, recorded) ++ freeze(root, recorded, base || Gatehouse.Base.ref(root))
  end

  defp drift(rows, recorded) do
    missing =
      for row <- rows -- recorded,
          do: "#{label(row)} is a step of Ops.Gates with no row in #{@path}"

    extra =
      for row <- recorded -- rows,
          do: "#{label(row)} has a row in #{@path} and no step in Ops.Gates"

    case missing ++ extra do
      [] -> []
      lines -> lines ++ ["write the rows with Ops.GateFreeze.render(Ops.GateFreeze.listed())"]
    end
  end

  defp label({gate, step}), do: "`#{step}` (#{gate})"

  defp freeze(root, recorded, base) do
    with true <- File.dir?(Path.join(root, @freeze)),
         {:ok, base_rows} <- base_rows(root, base) do
      head = recorded |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
      before = base_rows |> Enum.map(&elem(&1, 1)) |> Enum.uniq()
      judge(root, head -- before, before -- head)
    else
      _ -> []
    end
  end

  defp judge(_root, added, removed) when length(added) <= length(removed), do: []

  defp judge(root, added, removed) do
    {incidents, malformed} = incidents(root)
    proven = for {step, log, nil} <- incidents, do: {step, log}
    cited = proven |> Enum.map(&elem(&1, 0)) |> MapSet.new()
    uncited = Enum.reject(added, &MapSet.member?(cited, &1))

    if length(uncited) <= length(removed) do
      malformed
    else
      malformed ++ Enum.map(uncited, &refusal(&1, incidents))
    end
  end

  defp refusal(step, incidents) do
    problems = for {^step, log, problem} <- incidents, problem != nil, do: "#{log} #{problem}"

    "step `#{step}` was added with no step removed (verification/FR-1175): remove a step, " <>
      "or cite a server incident in a change's `gate_incident:` with its `log:`" <>
      Enum.map_join(problems, "", &"; cited log #{&1}")
  end

  defp base_rows(root, base) do
    with {fork, 0} <-
           System.cmd("git", ["merge-base", base, "HEAD"], cd: root, stderr_to_stdout: true),
         {text, 0} <-
           System.cmd("git", ["show", "#{String.trim(fork)}:#{@path}"],
             cd: root,
             stderr_to_stdout: true
           ) do
      {:ok, read(text)}
    else
      _ -> :none
    end
  end

  defp incidents(root) do
    changes = Path.join(root, "openspec/changes")

    results =
      for yaml <- Path.wildcard(Path.join(changes, "*/.openspec.yaml"), match_dot: true),
          dir = Path.dirname(yaml),
          change = Path.basename(dir),
          change != "archive" do
        with {:ok, metadata} <- Metadata.parse(File.read!(yaml)),
             {:ok, entries} <- Metadata.gate_incidents(metadata, change) do
          {:ok, for(%{step: step, log: log} <- entries, do: {step, log, proof(dir, log)})}
        else
          {:error, reason} -> {:error, reason}
        end
      end

    {for({:ok, list} <- results, item <- list, do: item),
     for({:error, reason} <- results, do: reason)}
  end

  defp proof(dir, log) do
    path = Path.join(dir, log)

    cond do
      not File.regular?(path) -> "is missing"
      not names_incident?(File.read!(path)) -> "names no host, commit and time"
      true -> nil
    end
  end

  defp names_incident?(text) do
    text =~ ~r/\bhost\b|@[\w.-]+|\b\d{1,3}(\.\d{1,3}){3}\b/i and
      text =~ ~r/\b[0-9a-f]{7,40}\b/ and
      text =~ ~r/\b\d{1,2}:\d{2}\b/
  end
end

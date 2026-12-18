defmodule Gatehouse.OpenSpec.Scope do
  @moduledoc """
  Which findings of `Gatehouse.OpenSpec.checks/0` block (`verification/FR-9200`).
  `changes/archive/` is history: its findings count only where the diff
  touches it. The diff scope blocks on findings in files the diff against
  the base touches, or in changes whose files it touches; an `unlinked`
  finding there blocks only for an id the diff adds. The full sweep blocks
  only when a check's count rises over its row in
  `<openspec root>/check.baseline`, or a check has no row there.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Finding

  @file_name "check.baseline"

  @type judged :: [{module(), [Finding.t()]}]

  @doc """
  Each check with its findings judged by `scope`: `{:diff, ref}` or `:all`.
  A diff that git cannot take is swept whole.
  """
  @spec judge(Path.t(), {:diff, String.t()} | :all) :: judged()
  def judge(root, {:diff, ref}) do
    case Gatehouse.Base.changes(root, ref) do
      {:ok, changes} -> diff(root, ref, Enum.map(changes, &elem(&1, 1)))
      {:error, _} -> judge(root, :all)
    end
  end

  def judge(root, :all), do: ratchet(root, live(root, []))

  @doc "Each check with its findings, archive dropped unless in `touched`, `blocking` set as its check blocks."
  @spec live(Path.t(), [String.t()]) :: judged()
  def live(root, touched) do
    settings = Gatehouse.OpenSpec.settings(root)
    # TODO(lgsoftgates): read each check's level from the block/autofix/warn/remove register.
    for check <- Gatehouse.OpenSpec.checks() do
      blocks = Gatehouse.Check.blocking?(check)

      findings =
        for finding <- check.findings(root),
            not archived?(finding.file, settings) or touched?(finding.file, touched, settings),
            do: %{finding | blocking: Finding.blocks?(finding, blocks)}

      {check, findings}
    end
  end

  defp diff(root, ref, touched) do
    settings = Gatehouse.OpenSpec.settings(root)

    for {check, findings} <- live(root, touched) do
      {inside, outside} = Enum.split_with(findings, &touched?(&1.file, touched, settings))
      inside = Enum.map(inside, &debt(&1, root, ref))
      {check, inside ++ note(outside, "outside the diff against #{ref}; `--all` sweeps them")}
    end
  end

  defp debt(%{rule: "unlinked", blocking: true} = finding, root, ref) do
    [id | _] = String.split(finding.message, " ", parts: 2)

    case Gatehouse.Base.show(root, ref, finding.file) do
      {:ok, text} -> if String.contains?(text, id), do: demote(finding), else: finding
      :error -> finding
    end
  end

  defp debt(finding, _root, _ref), do: finding

  @doc """
  `judged` against the baseline at `root`: a check within its row keeps
  one note; one over it, or with no row, blocks. With no baseline file
  every finding blocks as its check does.
  """
  @spec ratchet(Path.t(), judged()) :: judged()
  def ratchet(root, judged) do
    case read(root) do
      nil -> judged
      rows -> Enum.map(judged, &ratchet_one(&1, rows, root))
    end
  end

  defp ratchet_one({check, findings}, rows, root) do
    count = Enum.count(findings, & &1.blocking)

    case rows do
      %{^check => allowed} when count <= allowed ->
        {check,
         note(
           findings,
           "with #{count} blocking, within the baseline of #{allowed} in #{path(root)}"
         )}

      %{^check => allowed} ->
        {check, findings ++ [rose(root, "rose from #{allowed} to #{count}")]}

      _ ->
        {check, findings ++ [rose(root, "has no row; a new check enters with its row")]}
    end
  end

  defp rose(root, why),
    do: %Finding{
      rule: "baseline",
      file: path(root),
      blocking: true,
      message:
        "#{why}: fix the findings above, or record them with `mix gatehouse.openspec.check --baseline`"
    }

  defp note([], _text), do: []

  defp note(findings, text),
    do: [%Finding{rule: "scope", advisory: true, message: "#{length(findings)} findings #{text}"}]

  defp demote(finding), do: %{finding | blocking: false, advisory: true}

  @doc "The blocking count of each check in `judged`."
  @spec counts(judged()) :: %{module() => non_neg_integer()}
  def counts(judged),
    do: Map.new(judged, fn {check, fs} -> {check, Enum.count(fs, & &1.blocking)} end)

  @doc "The baseline rows at `root`, or `nil` when it has no file."
  @spec read(Path.t()) :: %{module() => non_neg_integer()} | nil
  def read(root) do
    case File.read(Path.join(root, path(root))) do
      {:ok, text} ->
        for line <- String.split(text, "\n", trim: true),
            not String.starts_with?(line, "#"),
            [name, count] = String.split(line, "\t"),
            into: %{},
            do: {Module.concat([name]), String.to_integer(count)}

      {:error, _} ->
        nil
    end
  end

  @doc "Writes `counts` as the baseline at `root`."
  @spec write(Path.t(), %{module() => non_neg_integer()}) :: :ok
  def write(root, counts) do
    rows =
      for {check, n} <- Enum.sort_by(counts, &inspect(elem(&1, 0))),
          do: "#{inspect(check)}\t#{n}\n"

    file = Path.join(root, path(root))
    File.mkdir_p!(Path.dirname(file))

    File.write!(
      file,
      [
        "# Blocking findings per check of `mix gatehouse.openspec.check --all`; counts only fall.\n",
        "# `mix gatehouse.openspec.check --baseline` rewrites it.\n" | rows
      ]
    )
  end

  @doc "The baseline's path under the project root."
  @spec path(Path.t()) :: String.t()
  def path(root), do: Path.join(Gatehouse.OpenSpec.settings(root)[:root], @file_name)

  defp archived?(nil, _settings), do: false

  defp archived?(file, settings),
    do: String.contains?("/" <> file, "/" <> settings[:root] <> "/changes/archive/")

  @doc "Whether `file`, or the change that holds it, is among the `touched` paths; a finding with no file always is."
  @spec touched?(String.t() | nil, [String.t()], keyword()) :: boolean()
  def touched?(nil, _touched, _settings), do: true

  def touched?(file, touched, settings) do
    file = String.trim_trailing(file, "/")
    dir = change_dir(file, settings)

    Enum.any?(touched, fn path ->
      path == file or String.starts_with?(path, file <> "/") or
        (dir != nil and change_dir(path, settings) == dir)
    end)
  end

  defp change_dir(path, settings) do
    changes = Regex.escape(settings[:root]) <> "/changes/"

    case Regex.run(~r{^((?:.*/)?#{changes}(?:archive/)?[^/]+)/}, path <> "/") do
      [_, dir] -> if Path.basename(dir) == "archive", do: nil, else: dir
      nil -> nil
    end
  end
end

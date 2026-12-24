defmodule Gatehouse.DepsDrift do
  @moduledoc """
  The bumps the locked dependencies need (`testing/FR-1385`), as candidates
  a lane can take.

  Three kinds:

  * `advisory`: an advisory of `mix deps.audit` that `deps.accepted` does
    not name, from the findings of `Gatehouse.DepsAudit` (`testing/FR-297`),
    with the lock, the locked version, the first patched version above it
    when the advisory names one, and the lock's writer (`testing/FR-938`).
  * `retired`: a retired package `mix hex.audit` names and `deps.accepted`
    does not.
  * `breaking`: a direct dependency of an audited project whose latest
    release lies outside its requirement. `mix hex.outdated` names the rows
    whose update is not possible; `mix hex.outdated PACKAGE` names the
    requirement, and a package with no `mix.exs` row there is transitive and
    left to its parent. The parser, not the exit status, decides:
    `mix hex.outdated` exits 1 whenever something is outdated.

  An audit that could not check, or a `mix hex.outdated` whose output holds
  no table, is an error naming it. The audits and `deps.accepted` are read
  as they are; nothing here accepts or changes a finding.
  """

  alias Gatehouse.DepsAudit

  @type kind :: :advisory | :retired | :breaking

  @typedoc """
  A bump. `target` is the version that clears it (the first patched version,
  or the latest release), `nil` when none is known. `writer` is the command
  that moves the package in its lock and the directory it runs in, for an
  advisory or a retired package; `requirement` the `mix.exs` requirement a
  breaking release lies outside.
  """
  @type candidate :: %{
          kind: kind(),
          package: String.t(),
          lockfile: Path.t(),
          project: Path.t(),
          version: String.t(),
          target: String.t() | nil,
          advisory: String.t() | nil,
          title: String.t() | nil,
          requirement: String.t() | nil,
          writer: %{cd: Path.t(), command: String.t()} | nil
        }

  @typedoc "Runs `mix hex.outdated` with the arguments in the project directory."
  @type outdated :: ([String.t()], Path.t() -> DepsAudit.output())

  @ansi ~r/\e\[[0-9;]*m/
  @outdated_header ~r/^Dependency\s+Current\s+Latest\s+Status\s*$/
  @requirement_header ~r/^Source\s+Requirement\s+Up-to-date\s*$/

  @doc """
  The candidates under `root`, or the audits that could not run.

  Options, each for a test: `:audits` (a function of the root returning
  `t:Gatehouse.DepsAudit.audits/0`, default `Gatehouse.DepsAudit.audits/1`),
  `:outdated` (`t:outdated/0`, default runs `mix hex.outdated`) and
  `:projects` (the project directories relative to the root, default each
  directory of a lock `Gatehouse.DepsAudit.lockfiles/1` lists, but a test's fixture).
  """
  @spec candidates(Path.t(), keyword()) :: {:ok, [candidate()]} | {:error, [String.t()]}
  def candidates(root, opts \\ []) do
    audits = Keyword.get(opts, :audits, &DepsAudit.audits/1).(root)
    outdated = Keyword.get(opts, :outdated, &hex_outdated/2)

    projects =
      Keyword.get_lazy(opts, :projects, fn ->
        for lock <- DepsAudit.lockfiles(root),
            not String.contains?(lock, "test/fixtures/"),
            uniq: true,
            do: Path.dirname(lock)
      end)

    findings = DepsAudit.findings(audits)
    {retired, retired_errors} = retired(findings, audits.hex)

    {breaking, outdated_errors} =
      projects
      |> Enum.map(&breaking(&1, fn args -> outdated.(args, Path.join(root, &1)) end))
      |> Enum.reduce({[], []}, fn {found, errors}, {all, all_errors} ->
        {all ++ found, all_errors ++ errors}
      end)

    errors =
      for({audit, message} <- findings.unchecked, do: "mix #{name(audit)}: #{message}") ++
        retired_errors ++ outdated_errors

    case errors do
      [] -> {:ok, Enum.map(findings.advisories, &advisory/1) ++ retired ++ breaking}
      errors -> {:error, errors}
    end
  end

  @doc "One line for a person per candidate."
  @spec describe(candidate()) :: String.t()
  def describe(%{kind: :advisory} = c),
    do:
      "advisory #{c.lockfile}: #{c.package} #{c.version} -> #{c.target || "no patched version"} " <>
        "(#{c.advisory} #{c.title}); #{DepsAudit.writer_text(c.writer)}"

  def describe(%{kind: :retired} = c),
    do:
      "retired #{c.lockfile}: #{c.package} #{c.version} (#{c.title}); " <>
        DepsAudit.writer_text(c.writer)

  def describe(%{kind: :breaking} = c),
    do:
      "breaking #{c.lockfile}: #{c.package} #{c.version}, requirement #{c.requirement}, " <>
        "latest #{c.target}; raise the requirement in #{Path.join(c.project, "mix.exs")}"

  defp name(:deps_audit), do: "deps.audit"
  defp name(:hex_audit), do: "hex.audit"

  defp advisory(advisory) do
    %{
      kind: :advisory,
      package: advisory.package,
      lockfile: advisory.lockfile,
      project: Path.dirname(advisory.lockfile),
      version: advisory.version,
      target: first_patched(advisory.patched, advisory.version),
      advisory: advisory.id,
      title: advisory.title,
      requirement: nil,
      writer: advisory.writer
    }
  end

  # The lowest patched version above the locked one; the first named when
  # the versions do not parse.
  defp first_patched([], _version), do: nil

  defp first_patched(patched, version) do
    parsed =
      for text <- patched,
          {:ok, candidate} <- [Version.parse(text)],
          match?({:ok, _}, Version.parse(version)),
          Version.compare(candidate, version) == :gt,
          do: candidate

    case Enum.sort(parsed, Version) do
      [lowest | _] -> to_string(lowest)
      [] -> hd(patched)
    end
  end

  # `mix hex.audit` prints its retired packages under `Retired:`, one
  # indented `PACKAGE VERSION REASON` row each. It audits the root lock.
  defp retired(%{hex_found: []}, _hex), do: {[], []}

  defp retired(_findings, {output, _status}) do
    lines = output |> String.replace(@ansi, "") |> String.split("\n")

    rows =
      lines
      |> Enum.drop_while(&(String.trim(&1) != "Retired:"))
      |> Enum.drop(1)
      |> Enum.take_while(&String.starts_with?(&1, " "))
      |> Enum.flat_map(fn line ->
        case Regex.run(~r/^\s+(\S+)\s+(\d\S*)\s*(.*)$/, line) do
          [_, package, version, reason] -> [retired_candidate(package, version, reason)]
          nil -> []
        end
      end)

    cond do
      rows != [] ->
        {rows, []}

      output =~ "Found retired packages" ->
        {[], ["mix hex.audit: retired packages that do not parse: #{excerpt(output)}"]}

      true ->
        {[], []}
    end
  end

  defp retired_candidate(package, version, reason) do
    %{
      kind: :retired,
      package: package,
      lockfile: "mix.lock",
      project: ".",
      version: version,
      target: nil,
      advisory: nil,
      title: String.trim(reason),
      requirement: nil,
      writer: %{cd: ".", command: "mix deps.update #{package}"}
    }
  end

  defp breaking(project, outdated) do
    case table(outdated.([]), @outdated_header) do
      {:ok, rows} ->
        rows
        |> Enum.flat_map(fn row ->
          case Regex.run(~r/^(\S+)\s+(\S+)\s+(\S+)\s+Update not possible\s*$/, row) do
            [_, package, current, latest] -> [{package, current, latest}]
            nil -> []
          end
        end)
        |> Enum.map(fn {package, current, latest} ->
          requirement(project, package, current, latest, outdated.([package]))
        end)
        |> Enum.reduce({[], []}, fn
          {:ok, nil}, acc -> acc
          {:ok, candidate}, {found, errors} -> {found ++ [candidate], errors}
          {:error, error}, {found, errors} -> {found, errors ++ [error]}
        end)

      :none ->
        {[], []}

      {:error, output} ->
        {[], ["mix hex.outdated could not run in #{project}: #{excerpt(output)}"]}
    end
  end

  # A direct dependency has a `mix.exs` row in `mix hex.outdated PACKAGE`.
  defp requirement(project, package, current, latest, output) do
    case table(output, @requirement_header) do
      {:ok, rows} ->
        direct =
          Enum.find_value(rows, fn row ->
            case Regex.run(~r/^(\S*mix\.exs)\s+(.+?)\s+(Yes|No)\s*$/, row) do
              [_, _source, requirement, _] -> requirement
              nil -> nil
            end
          end)

        {:ok, direct && breaking_candidate(project, package, current, latest, direct)}

      _ ->
        {:error,
         "mix hex.outdated #{package} could not run in #{project}: #{excerpt(elem(output, 0))}"}
    end
  end

  defp breaking_candidate(project, package, current, latest, requirement) do
    %{
      kind: :breaking,
      package: package,
      lockfile: if(project == ".", do: "mix.lock", else: Path.join(project, "mix.lock")),
      project: project,
      version: current,
      target: latest,
      advisory: nil,
      title: nil,
      requirement: requirement,
      writer: nil
    }
  end

  # The rows under `header`, up to the first blank line. No table: nothing
  # to report when the command exited 0, else the command could not run.
  defp table({output, status}, header) do
    lines = output |> String.replace(@ansi, "") |> String.split("\n")

    case Enum.drop_while(lines, &(not Regex.match?(header, &1))) do
      [_header | rows] -> {:ok, Enum.take_while(rows, &(String.trim(&1) != ""))}
      [] when status == 0 -> :none
      [] -> {:error, output}
    end
  end

  @doc false
  @spec hex_outdated([String.t()], Path.t(), outdated()) :: DepsAudit.output()
  def hex_outdated(args, dir, mix \\ &mix/2) do
    # `mix hex.outdated` stops in a project whose dependencies were never fetched.
    case args == [] and mix.(["deps.get", "--check-locked"], dir) do
      {_, status} = failed when status != 0 -> failed
      _ -> mix.(["hex.outdated" | args], dir)
    end
  end

  defp mix(args, dir), do: System.cmd("mix", args, cd: dir, stderr_to_stdout: true)

  defp excerpt(text) do
    text = text |> String.replace_invalid() |> String.trim()
    if String.length(text) > 200, do: String.slice(text, -200, 200), else: text
  end
end

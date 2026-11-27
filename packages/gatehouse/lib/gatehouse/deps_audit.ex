defmodule Gatehouse.DepsAudit do
  @moduledoc """
  Audits the locked dependencies (`testing/FR-297`): `mix hex.audit` for
  retired packages and `mix deps.audit` for advisories in every git-tracked
  `mix.lock` with a `mix.exs` beside it, a prebuilt template's included
  (`testing/FR-941`). A finding no `deps.accepted` row names is reported as an
  advisory and blocks nothing; a row without a package and a reason fails; a
  row that matches nothing, a feed that cannot be fetched and a report that
  does not parse are reported.

  Each finding names its lock and that lock's writer (`testing/FR-938`):
  `mix deps.update <package>` in the lock's directory, or the command a row of
  `@writers` or `.gatehouse.exs` `deps_audit: [writers: [{lock, command}]]`
  names for the lock, followed by the package. A `deps.accepted` row is
  `<advisory id or CVE> <package> <reason>` or `retired <package> <reason>`;
  `#` starts a comment.
  """

  @file_name "deps.accepted"
  @cve ~r/CVE-\d{4}-\d+/
  @hex_found ["Found retired packages", "Found packages with security advisories"]
  @lockfiles ":(glob)**/mix.lock"
  @writers [
    {"docker/sandbox-prewarm/mix.lock", "mix lagrange_gen.prewarm.lock --write --update"}
  ]
  @audit_command ["deps.audit", "--format", "json"]

  @type report :: %{
          failing: [String.t()],
          advisories: [String.t()],
          reported: [String.t()],
          accepted: non_neg_integer()
        }

  @doc "Runs both audits under `root` and reports them against its `deps.accepted`."
  @spec run(Path.t()) :: report()
  def run(root) do
    accepted_file = Path.join(root, @file_name)
    accepted = if File.regular?(accepted_file), do: File.read!(accepted_file), else: ""
    rows = rows(accepted)

    env = [
      {"HEX_IGNORE_ADVISORIES", ids(rows, &(&1 != "retired"))},
      {"HEX_IGNORE_RETIREMENTS", ids(rows, &(&1 == "retired"))},
      {"ELIXIR_ERL_OPTIONS", erl_options()}
    ]

    hex = System.cmd("mix", ["hex.audit"], cd: root, stderr_to_stdout: true, env: env)
    lockfiles = lockfiles(root)
    audit = advisory_audit(root, lockfiles, env)

    locked =
      for lockfile <- lockfiles,
          package <- root |> Path.join(lockfile) |> Mix.Dep.Lock.read() |> Map.keys(),
          uniq: true,
          do: to_string(package)

    writers = Keyword.get(Gatehouse.Config.section(:deps_audit, root), :writers, [])
    report(hex, audit, accepted, locked, writers ++ @writers)
  end

  @doc false
  @spec lockfiles(Path.t()) :: [Path.t()]
  def lockfiles(root) do
    listed =
      case System.cmd("git", ["ls-files", "-z", "--", @lockfiles],
             cd: root,
             stderr_to_stdout: true
           ) do
        {out, 0} -> String.split(out, <<0>>, trim: true)
        _ -> ["mix.lock"]
      end

    Enum.filter(listed, fn lockfile ->
      File.regular?(Path.join(root, lockfile)) and
        File.regular?(Path.join([root, Path.dirname(lockfile), "mix.exs"]))
    end)
  end

  # `mix deps.audit --path` reads only `mix.lock` and `apps/**/mix.lock`, so
  # every other lock goes under `apps/` in the scope, and the scope's prefix
  # comes off the report's lockfile paths.
  defp advisory_audit(root, lockfiles, env) do
    scope =
      Path.join(
        System.tmp_dir!(),
        "gatehouse-deps-audit-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    for lockfile <- lockfiles do
      copy = if lockfile == "mix.lock", do: lockfile, else: Path.join("apps", lockfile)
      File.mkdir_p!(Path.join(scope, Path.dirname(copy)))
      File.cp!(Path.join(root, lockfile), Path.join(scope, copy))
    end

    try do
      {output, status} =
        System.cmd("mix", @audit_command ++ ["--path", scope],
          cd: root,
          stderr_to_stdout: true,
          env: env
        )

      {output |> String.replace(scope <> "/apps/", "") |> String.replace(scope <> "/", ""),
       status}
    after
      File.rm_rf(scope)
    end
  end

  defp erl_options,
    do:
      String.trim("#{System.get_env("ELIXIR_ERL_OPTIONS")} -kernel standard_io_encoding unicode")

  # `mix hex.audit`'s and `mix deps.audit --format json`'s `{output, status}`
  # against the text of `deps.accepted`, the locked package names and the
  # lock-to-writer rows, each a lock's path and the command that updates a
  # package in it.
  @doc false
  @spec report(
          {String.t(), integer()},
          {String.t(), integer()},
          String.t(),
          [String.t()],
          [{Path.t(), String.t()}]
        ) :: report()
  def report(hex, audit, accepted, locked, writers \\ @writers) do
    rows = rows(accepted)
    {found, unchecked} = advisories(audit)
    matched = for advisory <- found || [], do: {advisory, match(advisory, rows)}

    advisories =
      for({advisory, nil} <- matched, do: describe(advisory, writers)) ++ hex_found(hex)

    stale =
      for {line, id, package, _reason} = row <- rows,
          package not in locked or
            (id != "retired" and found != nil and
               not Enum.any?(matched, &(elem(&1, 1) == row))),
          do: "deps.accepted:#{line}: #{id} #{package} matches nothing locked; remove the row"

    %{
      failing: Enum.flat_map(rows, &unreasoned/1),
      advisories: advisories,
      reported: unchecked ++ hex_reported(hex) ++ stale,
      accepted: Enum.count(matched, &elem(&1, 1))
    }
  end

  defp rows(text) do
    for {line, n} <- text |> String.split("\n") |> Enum.with_index(1),
        content = line |> String.split("#", parts: 2) |> hd() |> String.trim(),
        content != "",
        [id, package | reason] = String.split(content, " ", parts: 3, trim: true) ++ [nil, nil],
        do: {n, id, package, reason |> List.first() |> then(&(&1 && String.trim(&1)))}
  end

  defp ids(rows, keep?) do
    Enum.map_join(for({_, id, package, _} <- rows, keep?.(id), do: {id, package}), ",", fn
      {"retired", package} -> package
      {id, _} -> id
    end)
  end

  defp unreasoned({line, id, _package, reason}) when reason in [nil, ""],
    do: ["deps.accepted:#{line}: #{id} needs a package and a reason"]

  defp unreasoned(_row), do: []

  defp advisories({output, _status}) do
    line =
      output
      |> String.split("\n")
      |> Enum.filter(&String.starts_with?(&1, "{"))
      |> List.last("")

    case JSON.decode(line) do
      {:ok, %{"vulnerabilities" => found}} -> {Enum.map(found, &advisory/1), []}
      _ when line == "" -> {nil, [unavailable(output)]}
      error -> {nil, [unparsed(line, error)]}
    end
  end

  defp unparsed(line, error) do
    "`mix #{Enum.join(@audit_command, " ")}` printed a report that does not parse " <>
      "(#{inspect(error)}), advisories unchecked: #{excerpt(line)}"
  end

  defp advisory(%{"dependency" => dependency, "advisory" => advisory}) do
    text = "#{advisory["title"]} #{advisory["description"]}"

    %{
      id: advisory["id"],
      package: dependency["package"],
      version: dependency["version"],
      lockfile: dependency["lockfile"] || "mix.lock",
      title: advisory["title"],
      aliases: [advisory["id"] | Regex.scan(@cve, text) |> List.flatten()],
      patched: advisory["first_patched_versions"] || []
    }
  end

  defp unavailable(output) do
    if output =~ "could not be found",
      do:
        "mix deps.audit is not available: add {:mix_audit, \"~> 2.1\", only: [:dev, :test], runtime: false}",
      else: "advisory feed unavailable, advisories unchecked: #{last_line(output)}"
  end

  defp match(advisory, rows) do
    Enum.find(rows, fn {_, id, package, _} ->
      package == advisory.package and id in advisory.aliases
    end)
  end

  defp describe(advisory, writers) do
    clears =
      case advisory.patched do
        [] ->
          "no patched version yet; accept it in deps.accepted with a reason"

        patched ->
          "patched in #{Enum.join(patched, ", ")}; #{writer(advisory, writers)} clears it when that is in range"
      end

    "#{advisory.lockfile}: #{advisory.package} #{advisory.version}: #{advisory.id} #{advisory.title}; #{clears}"
  end

  defp writer(%{lockfile: lockfile, package: package}, writers) do
    case List.keyfind(writers, lockfile, 0) do
      {_lock, command} -> "`#{command} #{package}`"
      nil when lockfile == "mix.lock" -> "`mix deps.update #{package}`"
      nil -> "`mix deps.update #{package}` in #{Path.dirname(lockfile)}"
    end
  end

  defp hex_found({output, status}) do
    if status != 0 and Enum.any?(@hex_found, &(output =~ &1)),
      do: ["mix hex.audit:\n" <> (output |> String.trim() |> String.replace_invalid())],
      else: []
  end

  defp hex_reported({_output, 0}), do: []

  defp hex_reported({output, _status} = hex) do
    if hex_found(hex) == [],
      do: ["retirement feed unavailable, retirements unchecked: #{last_line(output)}"],
      else: []
  end

  defp last_line(output),
    do: output |> String.trim() |> String.split("\n") |> List.last() |> excerpt()

  defp excerpt(text) do
    text = String.replace_invalid(text)
    if String.length(text) > 200, do: String.slice(text, 0, 200) <> "...", else: text
  end
end

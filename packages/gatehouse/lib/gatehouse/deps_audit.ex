defmodule Gatehouse.DepsAudit do
  @moduledoc """
  Audits the locked dependencies (`testing/FR-297`): `mix hex.audit` for
  retired packages and `mix deps.audit` for advisories in the git-tracked
  lockfiles. A finding fails unless a row of `deps.accepted` names it; a row
  that matches nothing is reported as stale, and an audit that cannot fetch
  its feed, or prints a report that does not parse, is reported.

  Every tracked `mix.lock` with a `mix.exs` beside it is audited, a prebuilt
  template's included (`testing/FR-941`), and each finding names its lock and
  that lock's writer (`testing/FR-938`): `mix deps.update <package>` in the
  lock's directory, unless a row of `@writers` or of `.gatehouse.exs`
  `deps_audit: [writers: [{lock, command}]]` names the lock, in which case the
  fix is that command followed by the package.

  A `deps.accepted` row is `<advisory id or CVE> <package> <reason>`, or
  `retired <package> <reason>`; `#` starts a comment.

  Off the base, a finding on a lock row the diff against the base's fork
  neither adds nor changes is a base finding (`testing/FR-1402`): reported,
  not failing, and recorded once per fork, package and advisory as a
  `deps_base_finding` event. On the base, or with no fork, every finding fails.
  """

  @file_name "deps.accepted"
  @cve ~r/CVE-\d{4}-\d+/
  @hex_found ["Found retired packages", "Found packages with security advisories"]
  @lockfiles ":(glob)**/mix.lock"
  @writers [
    {"docker/sandbox-prewarm/mix.lock", "mix lagrange_gen.prewarm.lock --write --update"}
  ]
  @audit_command ["deps.audit", "--format", "json"]

  @type report :: %{failing: [String.t()], reported: [String.t()], accepted: non_neg_integer()}
  @type checked :: %{
          failing: [String.t()],
          reported: [String.t()],
          accepted: non_neg_integer(),
          base: [String.t()]
        }

  @doc "Runs both audits under `root` and reports them against its `deps.accepted`."
  @spec run(Path.t()) :: checked()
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
    check(root, hex, advisory_audit(root, lockfiles(root), env))
  end

  @doc """
  `mix hex.audit`'s and `mix deps.audit`'s `{output, status}` under `root`,
  reported against its `deps.accepted`, with the findings on lock rows the
  base also holds moved from `failing` to `base` (`testing/FR-1402`).
  """
  @spec check(Path.t(), {String.t(), integer()}, {String.t(), integer()}) :: checked()
  def check(root, hex, audit) do
    accepted_file = Path.join(root, @file_name)
    accepted = if File.regular?(accepted_file), do: File.read!(accepted_file), else: ""
    lockfiles = lockfiles(root)
    locks = Map.new(lockfiles, &{&1, lock_rows(Path.join(root, &1))})
    locked = for {_lockfile, rows} <- locks, package <- Map.keys(rows), uniq: true, do: package
    writers = Keyword.get(Gatehouse.Config.section(:deps_audit, root), :writers, [])
    {report, unaccepted} = evaluate(hex, audit, accepted, locked, writers ++ @writers)
    hex_rows = hex_rows(hex, Map.get(locks, "mix.lock", %{}))

    case base_fork(root) do
      {:ok, fork} -> split(root, fork, report, unaccepted, hex, hex_rows, locks)
      :none -> Map.put(report, :base, [])
    end
  end

  defp base_fork(root) do
    ref = Gatehouse.Base.ref(root)

    with nil <- Gatehouse.Base.skip(root, ref),
         {:ok, fork} <- Gatehouse.Base.fork(root, ref) do
      {:ok, fork}
    else
      _on_base_or_no_fork -> :none
    end
  end

  # A finding is the base's when its lock row is the same at the fork
  # (design D1); a hex.audit finding moves only when all its rows do.
  defp split(root, fork, report, unaccepted, hex, hex_rows, locks) do
    base_locks =
      Map.new(locks, fn {lockfile, _rows} -> {lockfile, base_lock(root, fork, lockfile)} end)

    held? = fn lockfile, package ->
      row = get_in(locks, [lockfile, package])
      row != nil and row == get_in(base_locks, [lockfile, package])
    end

    base =
      for {advisory, _line} = finding <- unaccepted,
          held?.(advisory.lockfile, advisory.package),
          do: finding

    hex_base =
      if hex_rows != [] and Enum.all?(hex_rows, &held?.(&1.lockfile, &1.package)),
        do: hex_rows,
        else: []

    moved = Enum.map(base, &elem(&1, 1)) ++ if(hex_base == [], do: [], else: hex_failing(hex))

    found =
      Enum.uniq_by(Enum.map(base, &elem(&1, 0)) ++ hex_base, &{&1.lockfile, &1.package, &1.id})

    Enum.each(found, &record(root, fork, &1))

    report
    |> Map.update!(:failing, &(&1 -- moved))
    |> Map.put(:base, Enum.map(found, &base_line/1))
  end

  defp lock_rows(path),
    do: Map.new(Mix.Dep.Lock.read(path), fn {package, row} -> {to_string(package), row} end)

  defp base_lock(root, fork, lockfile) do
    case System.cmd("git", ["show", "#{fork}:./#{lockfile}"], cd: root, stderr_to_stdout: true) do
      {text, 0} ->
        path =
          Path.join(
            System.tmp_dir!(),
            "gatehouse-base-lock-#{System.unique_integer([:positive])}"
          )

        try do
          File.write!(path, text)
          lock_rows(path)
        after
          File.rm(path)
        end

      _no_lock_at_fork ->
        %{}
    end
  end

  defp record(root, fork, finding) do
    data = %{
      "base" => fork,
      "package" => finding.package,
      "advisory" => Gatehouse.Events.key(finding.id),
      "lock" => Gatehouse.Events.key(finding.lockfile)
    }

    recorded =
      Enum.any?(
        Gatehouse.Events.read(root, kind: "deps_base_finding", with_test: true),
        &(&1["data"] == data)
      )

    with false <- recorded,
         {:error, line} <-
           Gatehouse.Events.append(root, "deps_base_finding", data, source: "deps.audit") do
      IO.warn(line, [])
    end
  end

  defp base_line(finding),
    do:
      "#{finding.lockfile}: #{finding.package} #{finding.version}: #{finding.id}; " <>
        "the base locks this row too, so the dependency refresh fixes it"

  # The package rows `mix hex.audit` printed under a finding, for the lock
  # it reads: the root `mix.lock`.
  defp hex_rows({output, _status} = hex, root_lock) do
    if hex_failing(hex) == [] do
      []
    else
      for line <- String.split(output, "\n"),
          [package, version | rest] <- [String.split(line, ~r/\s+/, trim: true)],
          hex_version(root_lock[package]) == version,
          uniq: true,
          do: %{
            lockfile: "mix.lock",
            package: package,
            version: version,
            id: hex_id(rest)
          }
    end
  end

  defp hex_id(["-", id | _rest]), do: id
  defp hex_id(_retirement), do: "retired"

  defp hex_version(row) when is_tuple(row) and elem(row, 0) == :hex, do: elem(row, 2)
  defp hex_version(_row), do: nil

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
  def report(hex, audit, accepted, locked, writers \\ @writers),
    do: hex |> evaluate(audit, accepted, locked, writers) |> elem(0)

  # The report and each unaccepted advisory with its failing line.
  defp evaluate(hex, audit, accepted, locked, writers) do
    rows = rows(accepted)
    {found, unchecked} = advisories(audit)
    matched = for advisory <- found || [], do: {advisory, match(advisory, rows)}

    unaccepted = for {advisory, nil} <- matched, do: {advisory, describe(advisory, writers)}

    failing =
      Enum.flat_map(rows, &unreasoned/1) ++ Enum.map(unaccepted, &elem(&1, 1)) ++ hex_failing(hex)

    stale =
      for {line, id, package, _reason} = row <- rows,
          package not in locked or
            (id != "retired" and found != nil and
               not Enum.any?(matched, &(elem(&1, 1) == row))),
          do: "deps.accepted:#{line}: #{id} #{package} matches nothing locked; remove the row"

    {%{
       failing: failing,
       reported: unchecked ++ hex_reported(hex) ++ stale,
       accepted: Enum.count(matched, &elem(&1, 1))
     }, unaccepted}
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

  defp hex_failing({output, status}) do
    if status != 0 and Enum.any?(@hex_found, &(output =~ &1)),
      do: ["mix hex.audit:\n" <> (output |> String.trim() |> String.replace_invalid())],
      else: []
  end

  defp hex_reported({_output, 0}), do: []

  defp hex_reported({output, _status} = hex) do
    if hex_failing(hex) == [],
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

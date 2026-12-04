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

  Off the base, a finding on a lock row the diff against the base's fork
  neither adds nor changes is a base finding (`testing/FR-1402`): reported
  apart from the advisories and recorded once per fork, package and advisory
  as a `deps_base_finding` event.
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
          required(:failing) => [String.t()],
          required(:advisories) => [String.t()],
          required(:reported) => [String.t()],
          required(:accepted) => non_neg_integer(),
          optional(:base) => [String.t()]
        }

  @typedoc "A command's `{output, exit status}`."
  @type output :: {String.t(), integer()}

  @typedoc """
  What the audits read: both audits' outputs, the text of `deps.accepted`,
  the locked package names and the lock-to-writer rows.
  """
  @type audits :: %{
          hex: output(),
          audit: output(),
          accepted: String.t(),
          locked: [String.t()],
          writers: [{Path.t(), String.t()}]
        }

  @typedoc """
  An advisory against a locked package. `writer` is the command that moves
  the package in its lock and the directory, relative to the root, it runs in.
  """
  @type advisory :: %{
          id: String.t(),
          package: String.t(),
          version: String.t(),
          lockfile: Path.t(),
          title: String.t() | nil,
          aliases: [String.t()],
          patched: [String.t()],
          writer: %{cd: Path.t(), command: String.t()}
        }

  @typedoc """
  The audits judged against `deps.accepted`, before they are rendered:
  `advisories` holds the advisories no row names, `hex_found` the retirement
  audit's finding, `unchecked` each audit that could not check, tagged by the
  audit, and `stale` the rows that match nothing.
  """
  @type findings :: %{
          required(:unreasoned) => [String.t()],
          required(:advisories) => [advisory()],
          required(:hex_found) => [String.t()],
          required(:unchecked) => [{:deps_audit | :hex_audit, String.t()}],
          required(:stale) => [String.t()],
          required(:accepted) => non_neg_integer(),
          optional(:base) => [String.t()]
        }

  @doc "Runs both audits under `root` and reports them against its `deps.accepted`."
  @spec run(Path.t()) :: report()
  def run(root) do
    audits = audits(root)
    audits |> findings() |> base(root, audits) |> render()
  end

  @doc """
  `mix hex.audit`'s and `mix deps.audit`'s `{output, status}` under `root`,
  reported against its `deps.accepted`, with the findings on lock rows the
  base also holds moved to `base` (`testing/FR-1402`).
  """
  @spec check(Path.t(), output(), output()) :: report()
  def check(root, hex, audit) do
    accepted_file = Path.join(root, @file_name)
    accepted = if File.regular?(accepted_file), do: File.read!(accepted_file), else: ""

    locked =
      for lockfile <- lockfiles(root),
          package <- root |> Path.join(lockfile) |> lock_rows() |> Map.keys(),
          uniq: true,
          do: package

    writers = Keyword.get(Gatehouse.Config.section(:deps_audit, root), :writers, [])

    audits = %{
      hex: hex,
      audit: audit,
      accepted: accepted,
      locked: locked,
      writers: writers ++ @writers
    }

    audits |> findings() |> base(root, audits) |> render()
  end

  defp base(findings, root, audits) do
    case base_fork(root) do
      {:ok, fork} -> split(findings, root, fork, audits.hex)
      :none -> findings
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

  defp split(findings, root, fork, hex) do
    locks = Map.new(lockfiles(root), &{&1, lock_rows(Path.join(root, &1))})

    base_locks =
      Map.new(locks, fn {lockfile, _rows} -> {lockfile, base_lock(root, fork, lockfile)} end)

    held? = fn lockfile, package ->
      row = get_in(locks, [lockfile, package])
      row != nil and row == get_in(base_locks, [lockfile, package])
    end

    {base, advisories} =
      Enum.split_with(findings.advisories, &held?.(&1.lockfile, &1.package))

    hex_rows = hex_rows(hex, Map.get(locks, "mix.lock", %{}))

    hex_base =
      if hex_rows != [] and Enum.all?(hex_rows, &held?.(&1.lockfile, &1.package)),
        do: hex_rows,
        else: []

    found = Enum.uniq_by(base ++ hex_base, &{&1.lockfile, &1.package, &1.id})
    Enum.each(found, &record(root, fork, &1))

    %{
      findings
      | advisories: advisories,
        hex_found: if(hex_base == [], do: findings.hex_found, else: [])
    }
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

  defp hex_rows({output, _status} = hex, root_lock) do
    if hex_found(hex) == [] do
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

  @doc "Runs both audits under `root` and returns what they read, unjudged."
  @spec audits(Path.t()) :: audits()
  def audits(root) do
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
    %{hex: hex, audit: audit, accepted: accepted, locked: locked, writers: writers ++ @writers}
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

  # ⚠️ `mix deps.audit --path` reads only `mix.lock` and `apps/**/mix.lock`, so every other
  # lock goes under `apps/` in the scope, and the scope's prefix comes off the report's paths.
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
    %{hex: hex, audit: audit, accepted: accepted, locked: locked, writers: writers}
    |> findings()
    |> render()
  end

  @doc "Judges what the audits read against `deps.accepted`, as structured findings."
  @spec findings(audits()) :: findings()
  def findings(%{hex: hex, audit: audit, accepted: accepted, locked: locked, writers: writers}) do
    rows = rows(accepted)
    {found, unchecked} = advisories(audit)
    matched = for advisory <- found || [], do: {advisory, match(advisory, rows)}

    stale =
      for {line, id, package, _reason} = row <- rows,
          package not in locked or
            (id != "retired" and found != nil and
               not Enum.any?(matched, &(elem(&1, 1) == row))),
          do: "deps.accepted:#{line}: #{id} #{package} matches nothing locked; remove the row"

    %{
      unreasoned: Enum.flat_map(rows, &unreasoned/1),
      advisories: for({advisory, nil} <- matched, do: with_writer(advisory, writers)),
      hex_found: hex_found(hex),
      unchecked:
        Enum.map(unchecked, &{:deps_audit, &1}) ++ Enum.map(hex_reported(hex), &{:hex_audit, &1}),
      stale: stale,
      accepted: Enum.count(matched, &elem(&1, 1))
    }
  end

  @doc "The report of `findings`: what fails the step, what it advises and what it reports."
  @spec render(findings()) :: report()
  def render(findings) do
    report = %{
      failing: findings.unreasoned,
      advisories: Enum.map(findings.advisories, &describe/1) ++ findings.hex_found,
      reported: Enum.map(findings.unchecked, &elem(&1, 1)) ++ findings.stale,
      accepted: findings.accepted
    }

    case findings do
      %{base: base} -> Map.put(report, :base, base)
      _off_base -> report
    end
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

  defp describe(advisory) do
    clears =
      case advisory.patched do
        [] ->
          "no patched version yet; accept it in deps.accepted with a reason"

        patched ->
          "patched in #{Enum.join(patched, ", ")}; #{writer_text(advisory.writer)} clears it when that is in range"
      end

    "#{advisory.lockfile}: #{advisory.package} #{advisory.version}: #{advisory.id} #{advisory.title}; #{clears}"
  end

  defp with_writer(%{lockfile: lockfile, package: package} = advisory, writers) do
    writer =
      case List.keyfind(writers, lockfile, 0) do
        {_lock, command} -> %{cd: ".", command: "#{command} #{package}"}
        nil -> %{cd: Path.dirname(lockfile), command: "mix deps.update #{package}"}
      end

    Map.put(advisory, :writer, writer)
  end

  @doc "A writer as a person reads it: the command, and its directory when not the root."
  @spec writer_text(%{cd: Path.t(), command: String.t()}) :: String.t()
  def writer_text(%{cd: ".", command: command}), do: "`#{command}`"
  def writer_text(%{cd: cd, command: command}), do: "`#{command}` in #{cd}"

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

defmodule Gatehouse.DepsAudit do
  @moduledoc """
  Audits the locked dependencies (`testing/FR-297`): `mix hex.audit` for
  retired packages and `mix deps.audit` for advisories in the git-tracked
  lockfiles. A finding fails unless a row of `deps.accepted` names it; a row
  that matches nothing is reported as stale, and an audit that cannot fetch
  its feed, or prints a report that does not parse, is reported.

  A `deps.accepted` row is `<advisory id or CVE> <package> <reason>`, or
  `retired <package> <reason>`; `#` starts a comment.
  """

  @file_name "deps.accepted"
  @cve ~r/CVE-\d{4}-\d+/
  @hex_found ["Found retired packages", "Found packages with security advisories"]
  @lockfiles ":(glob)**/mix.lock"
  @project_dirs ~w(apps packages)
  @audit_command ["deps.audit", "--format", "json"]

  @type report :: %{failing: [String.t()], reported: [String.t()], accepted: non_neg_integer()}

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
    audit = advisory_audit(root, env)

    locked =
      root |> Path.join("mix.lock") |> Mix.Dep.Lock.read() |> Map.keys() |> Enum.map(&to_string/1)

    report(hex, audit, accepted, locked)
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

    Enum.filter(listed, &(audited?(&1) and File.regular?(Path.join(root, &1))))
  end

  defp audited?("mix.lock"), do: true
  defp audited?(path), do: hd(Path.split(path)) in @project_dirs

  defp advisory_audit(root, env) do
    scope =
      Path.join(
        System.tmp_dir!(),
        "gatehouse-deps-audit-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    for lockfile <- lockfiles(root) do
      File.mkdir_p!(Path.join(scope, Path.dirname(lockfile)))
      File.cp!(Path.join(root, lockfile), Path.join(scope, lockfile))
    end

    try do
      System.cmd("mix", @audit_command ++ ["--path", scope],
        cd: root,
        stderr_to_stdout: true,
        env: env
      )
    after
      File.rm_rf(scope)
    end
  end

  defp erl_options,
    do:
      String.trim("#{System.get_env("ELIXIR_ERL_OPTIONS")} -kernel standard_io_encoding unicode")

  @doc """
  `mix hex.audit`'s and `mix deps.audit --format json`'s `{output, status}`
  against the text of `deps.accepted` and the locked package names.
  """
  @spec report({String.t(), integer()}, {String.t(), integer()}, String.t(), [String.t()]) ::
          report()
  def report(hex, audit, accepted, locked) do
    rows = rows(accepted)
    {found, unchecked} = advisories(audit)
    matched = for advisory <- found || [], do: {advisory, match(advisory, rows)}

    failing =
      Enum.flat_map(rows, &unreasoned/1) ++
        for({advisory, nil} <- matched, do: describe(advisory)) ++ hex_failing(hex)

    stale =
      for {line, id, package, _reason} = row <- rows,
          package not in locked or
            (id != "retired" and found != nil and
               not Enum.any?(matched, &(elem(&1, 1) == row))),
          do: "deps.accepted:#{line}: #{id} #{package} matches nothing locked; remove the row"

    %{
      failing: failing,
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
          "patched in #{Enum.join(patched, ", ")}; `mix deps.update #{advisory.package}` clears it when that is in range"
      end

    "#{advisory.package} #{advisory.version}: #{advisory.id} #{advisory.title}; #{clears}"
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

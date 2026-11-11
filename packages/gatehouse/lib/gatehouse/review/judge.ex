defmodule Gatehouse.Review.Judge do
  @moduledoc """
  An outside judge for `mix gatehouse.review` (`verification/FR-910`):
  `review: [judge: {cmd, env: [name]}]` runs `cmd` through `sh` with only
  `PATH` and the named variables, the report and the diff as JSON on stdin.
  It prints `{"findings": [{"rule", "file", "line", "claim", "failure",
  "fix"}]}`. A non-zero exit or other output lists the judge as not run. A
  finding citing a line the diff does not change, in a file no blast
  finding names, is dropped and counted. The judge must not be given
  write-capable tools: the diff is untrusted input.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Review.{Diff, Finding}

  @spec add(map(), Diff.t(), nil | {String.t(), keyword()}, [String.t()] | nil) :: map()
  def add(report, _diff, nil, _only), do: report

  def add(report, diff, {cmd, opts}, only) when is_binary(cmd) do
    status =
      if only && "judge" not in only,
        do: {:not_run, "not selected by --source"},
        else: call(cmd, Keyword.get(opts, :env, []), input(report, diff), diff.root)

    case status do
      {:ok, findings} ->
        {kept, dropped} = Enum.split_with(findings, &cited?(&1, diff, report.findings))

        %{
          report
          | sources: report.sources ++ [{:judge, :ran}],
            findings: report.findings ++ Enum.sort_by(kept, &{&1.file, &1.line}),
            dropped: report.dropped + length(dropped)
        }

      {:not_run, reason} ->
        %{report | sources: report.sources ++ [{:judge, {:not_run, reason}}]}
    end
  end

  defp input(report, diff) do
    {text, _} = System.cmd("git", ["diff", diff.base], cd: diff.root, stderr_to_stdout: true)

    report
    |> Gatehouse.Review.json()
    |> JSON.decode!()
    |> Map.put("diff", text)
    |> JSON.encode!()
  end

  defp call(cmd, names, input, root) do
    path = Path.join(System.tmp_dir!(), "gatehouse-judge-#{System.unique_integer([:positive])}")
    File.write!(path, input)

    env =
      for name <- ["PATH" | names], value = System.get_env(name), uniq: true do
        "#{name}=#{value}"
      end

    try do
      case System.cmd("env", ["-i" | env] ++ ["sh", "-c", cmd <> ~s( < "$1"), "sh", path],
             cd: root
           ) do
        {out, 0} -> parse(out)
        {_, code} -> {:not_run, "the judge exited #{code}"}
      end
    after
      File.rm(path)
    end
  end

  defp parse(out) do
    case JSON.decode(out) do
      {:ok, %{"findings" => list}} when is_list(list) -> findings(list)
      _ -> {:not_run, ~s(the judge printed no JSON object with a "findings" list)}
    end
  end

  defp findings(list) do
    {:ok,
     Enum.map(list, fn %{"file" => file} = map when is_binary(file) ->
       Finding.new!(
         source: :judge,
         rule: map["rule"],
         file: file,
         line: map["line"],
         claim: map["claim"],
         failure: map["failure"],
         fix: map["fix"]
       )
     end)}
  rescue
    error -> {:not_run, "the judge returned an invalid finding: " <> Exception.message(error)}
  end

  defp cited?(finding, diff, others) do
    case Map.get(diff.lines, finding.file) do
      :all ->
        true

      lines when is_list(lines) and lines != [] ->
        finding.line in lines or caller?(finding, others)

      _ ->
        caller?(finding, others)
    end
  end

  defp caller?(finding, others),
    do: Enum.any?(others, &(&1.source == :blast and &1.file == finding.file))
end

defmodule Gatehouse.Review do
  @moduledoc """
  One report per diff behind `mix gatehouse.review` (`verification/FR-906`):
  each configured source runs on the diff, and the report holds their
  findings and names each source that did not run, with its reason. A
  finding never fails the command.

  `.gatehouse.exs` may set `review: [sources: [...], judge: {cmd, env: [...]},
  mutant_budget: ms, yield: path]`; the keys are listed at `settings/1`.
  """
  @moduledoc tier: :public

  alias Gatehouse.Review.{Diff, Finding}

  @default_sources [Gatehouse.Review.Blast, Gatehouse.Review.Affected, Gatehouse.Review.Mutants]
  @shown 20
  @settings [sources: @default_sources, judge: nil, mutant_budget: 600_000, yield: nil]

  @type source_status :: :ran | {:not_run, String.t()}
  @type t :: %{
          base: String.t(),
          change: String.t() | nil,
          sources: [{atom(), source_status()}],
          findings: [Finding.t()],
          dropped: non_neg_integer()
        }

  @doc """
  The `review:` section under `root` with its defaults:

  * `sources` -- the sources run, each a `Gatehouse.Review.Source` module or `{module, opts}`;
  * `judge` -- `{cmd, env: [name]}`, a command given the report as JSON (`Gatehouse.Review.Judge`);
  * `mutant_budget` -- the milliseconds the mutant source may spend;
  * `yield` -- the yield rows' file, else `gatehouse/review.tsv` under the git directory.
  """
  @spec settings(Path.t()) :: keyword()
  def settings(root \\ Gatehouse.Config.root()),
    do: :review |> Gatehouse.Config.section(root) |> Keyword.validate!(@settings)

  @doc """
  The report on `root`'s working tree against `opts[:base]`. `opts`:
  `change:` the change it works under, `only:` the source names to run,
  `settings:` in place of `settings/1`.
  """
  @spec run(Path.t(), keyword()) :: t()
  def run(root, opts \\ []) do
    root = Path.expand(root)
    settings = Keyword.get_lazy(opts, :settings, fn -> settings(root) end)
    base = Keyword.get_lazy(opts, :base, fn -> Gatehouse.Base.ref(root) end)
    diff = Diff.read(root, base, Keyword.take(opts, [:change]))
    only = opts[:only] && Enum.map(opts[:only], &to_string/1)

    results =
      for source <- settings[:sources] do
        {module, source_opts} = source_spec(source)
        source_opts = Keyword.put_new(source_opts, :budget, settings[:mutant_budget])
        {module.name(), run_source(module, diff, source_opts, only)}
      end

    %{
      base: base,
      change: diff.change,
      sources: Enum.map(results, fn {name, {status, _}} -> {name, status} end),
      findings: Enum.flat_map(results, fn {_, {_, findings}} -> findings end),
      dropped: 0
    }
    |> Gatehouse.Review.Judge.add(diff, settings[:judge], only)
  end

  defp source_spec({module, opts}) when is_atom(module) and is_list(opts), do: {module, opts}
  defp source_spec(module) when is_atom(module), do: {module, []}

  defp run_source(module, diff, opts, only) do
    if only && to_string(module.name()) not in only do
      {{:not_run, "not selected by --source"}, []}
    else
      case module.run(diff, opts) do
        {:ok, findings} -> {:ran, Enum.sort_by(findings, &{&1.file, &1.line, &1.rule})}
        {:not_run, reason} -> {{:not_run, reason}, []}
      end
    end
  rescue
    error -> {{:not_run, "raised: " <> Exception.message(error)}, []}
  end

  @doc "The names of the sources that did not run, each with its reason."
  @spec not_run(t()) :: [{atom(), String.t()}]
  def not_run(report), do: for({name, {:not_run, reason}} <- report.sources, do: {name, reason})

  @doc "The report as Markdown."
  @spec markdown(t()) :: String.t()
  def markdown(report) do
    ran = for {name, :ran} <- report.sources, do: Atom.to_string(name)
    missing = not_run(report)

    [
      "## Review against #{report.base}#{if report.change, do: " (change #{report.change})"}\n\n",
      "Ran: #{if ran == [], do: "none", else: Enum.join(ran, ", ")}.\n",
      Enum.map(missing, fn {name, reason} -> "Not run: #{name}, #{reason}.\n" end),
      if(report.dropped > 0,
        do: "Dropped: #{report.dropped} judge finding(s) citing lines outside the diff.\n",
        else: ""
      ),
      "\n",
      summary(report.findings, missing),
      report.findings |> Enum.group_by(& &1.source) |> Enum.sort() |> Enum.map(&source_lines/1)
    ]
    |> IO.iodata_to_binary()
  end

  defp summary([], []), do: "No findings from any source.\n"

  defp summary([], missing),
    do:
      "No findings from the sources that ran. Not a clean diff: " <>
        Enum.map_join(missing, ", ", &Atom.to_string(elem(&1, 0))) <> " did not run.\n"

  defp summary(findings, _), do: "#{length(findings)} finding(s):\n\n"

  defp source_lines({source, findings}) do
    {shown, rest} = Enum.split(findings, @shown)

    [
      Enum.map(shown, &finding_line/1),
      if(rest == [],
        do: [],
        else: "- and #{length(rest)} more from #{source}; `--format json` lists them.\n"
      )
    ]
  end

  defp finding_line(%Finding{} = f) do
    "- `#{f.file}:#{f.line}` #{f.source}/#{f.rule}: #{f.claim} Fails: #{f.failure}" <>
      if(f.fix, do: " Fix: #{f.fix}", else: "") <> "\n"
  end

  @doc "The report as JSON."
  @spec json(t()) :: String.t()
  def json(report) do
    JSON.encode!(%{
      "base" => report.base,
      "change" => report.change,
      "sources" =>
        Enum.map(report.sources, fn
          {name, :ran} ->
            %{"name" => Atom.to_string(name), "status" => "ran"}

          {name, {:not_run, why}} ->
            %{"name" => "#{name}", "status" => "not_run", "reason" => why}
        end),
      "findings" => Enum.map(report.findings, &Finding.to_map/1),
      "dropped" => report.dropped
    })
  end
end

defmodule Gatehouse.OpenSpec.AshVerify do
  @moduledoc """
  The grader behind `mix gatehouse.openspec.ash_verify` (`verification/FR-1077`,
  `verification/FR-1078`, `verification/FR-1079`): a change's
  `contract.yaml` against the product's Ash DSL and the scenario tests in
  the change. Exit 0 is satisfied, 1 remaining work, 2 scope creep, 3
  cannot grade; 3 beats 2, which beats 1. The product configures it under
  `openspec: [ash_verify: [...]]`; the keys are listed at `settings/1`.
  """
  @moduledoc tier: :public

  @compile {:no_warn_undefined, [Ash.Domain.Info]}

  alias Gatehouse.OpenSpec.AshVerify.{
    ChangeFiles,
    Claims,
    CoverageRegistry,
    Creep,
    EscapeHatches,
    Facts,
    Implicit,
    Scenarios,
    Vocabulary
  }

  @defaults [
    domains: nil,
    app: nil,
    capabilities: %{},
    solo_task: nil,
    parallel: false,
    implicit: [],
    coverage_registry: nil
  ]

  @doc """
  The `ash_verify:` settings of the `openspec:` section under `root`, with
  `root`, `openspec` (the OpenSpec directory) and `trees` added. Keys:

  * `domains` -- the Ash domains graded: a list, or an MFA returning one;
    `nil`, those of the `ash_codegen: [projects:]` apps.
  * `app` -- the app a scenario naming none runs in, found under the
    `openspec: [trees:]`; `nil`, the root.
  * `capabilities` -- `requires:` names to probes, each a boolean, an MFA
    or a zero-arity function, merged over `default_capabilities/0`. A probe
    answering `nil`, `false` or `""` means the host lacks it.
  * `solo_task` -- the mix task re-running two or more scenarios alone in
    one app (`Gatehouse.OpenSpec.AshVerify.Solo`); `nil`, one `mix test` each.
  * `parallel` -- whether apps' test runs may go side by side.
  * `implicit` -- the `Gatehouse.OpenSpec.AshVerify.Implicit` modules listed.
  * `coverage_registry` -- the `Gatehouse.OpenSpec.AshVerify.CoverageRegistry`
    module a contract's `coverage_keys` are graded against; `nil`, they are
    an ungraded key.
  """
  @spec settings(Path.t()) :: keyword()
  def settings(root \\ Gatehouse.Config.root()) do
    openspec = Gatehouse.OpenSpec.settings(root)

    openspec[:ash_verify]
    |> Keyword.validate!(@defaults)
    |> Keyword.update!(:capabilities, &Map.merge(default_capabilities(), &1))
    |> Keyword.merge(
      root: root,
      openspec: Path.join(root, openspec[:root]),
      trees: openspec[:trees]
    )
  end

  @doc "The probes every product has: binaries on `PATH`, the OS, and the host markers."
  @spec default_capabilities() :: %{String.t() => term()}
  def default_capabilities do
    %{
      "docker" => {System, :find_executable, ["docker"]},
      "sandbox_exec" => {System, :find_executable, ["sandbox-exec"]},
      "gitlab-runner" => {System, :find_executable, ["gitlab-runner"]},
      "linux" => {__MODULE__, :linux?, []},
      "systemd" => {File, :dir?, ["/run/systemd/system"]},
      "production-host" => {File, :regular?, ["/etc/lagrange/production-host"]}
    }
  end

  @doc false
  def linux?, do: match?({:unix, :linux}, :os.type())

  @doc "The Ash domains `settings` grade."
  @spec domains(keyword()) :: [module()]
  def domains(settings) do
    case settings[:domains] do
      nil -> Gatehouse.AshCodegen.domains(settings[:root])
      {m, f, a} -> apply(m, f, a)
      list when is_list(list) -> list
    end
  end

  @doc "The DSL facts of `settings`' domains."
  @spec state(keyword()) :: map()
  def state(settings), do: settings |> domains() |> Facts.state()

  @doc """
  `{result, exit_code}` for `contract` against `actual` and `baseline`.
  Scenario verdicts, isolation, baseline age, the capability probes and what
  `Creep.measure/4` compares arrive in `opts`; nothing here runs or reads.
  """
  @spec evaluate(String.t(), map(), map(), map() | nil, keyword()) :: {map(), 0..3}
  def evaluate(change, contract, actual, baseline, opts \\ []) do
    {missing, unknown} =
      capabilities(contract, Keyword.get(opts, :capabilities, default_capabilities()))

    {remaining, satisfied} = Claims.evaluate(contract, actual)
    scenarios = scenarios(contract, Keyword.get(opts, :scenario_verdicts))
    order_dependent = Enum.map(Keyword.get(opts, :order_dependent, []), &"scenario:#{&1}")

    {isolation_work, passed} =
      if Keyword.get(opts, :order_dependent_is_work, false),
        do:
          {Enum.map(order_dependent, &order_dependent_work/1),
           scenarios.passed -- order_dependent},
        else: {[], scenarios.passed}

    coverage = opts[:coverage]
    {unknown_coverage, coverage_notes} = CoverageRegistry.unknown(contract, coverage)
    creep = Creep.measure(contract, actual, baseline, opts)

    result =
      Map.merge(creep, %{
        "change" => change,
        "remaining_work" => remaining ++ scenarios.failed ++ isolation_work,
        "satisfied" => satisfied ++ passed,
        "order_dependent" => order_dependent,
        "unconfirmed" => Enum.map(Keyword.get(opts, :unconfirmed, []), &"scenario:#{&1}"),
        "baseline_age_days" => Keyword.get(opts, :baseline_age_days),
        "implicit" => opts |> Keyword.get(:implicit, []) |> Enum.sort(),
        "missing_capabilities" => missing,
        "unknown_capabilities" => unknown,
        "unknown_coverage_keys" => unknown_coverage,
        "notes" => creep["notes"] ++ coverage_notes,
        "ungraded_keys" =>
          Vocabulary.ungraded_keys(
            if(coverage, do: Map.delete(contract, "coverage_keys"), else: contract)
          ),
        "unknown_resources" => Vocabulary.unknown_resources(contract, actual),
        "states_nothing" => Vocabulary.states_nothing?(contract),
        "ungradeable" =>
          scenarios.ungradeable ++ Creep.unread_paths(contract, opts[:changed_paths])
      })

    {result, code(result, Keyword.get(opts, :strict, false))}
  end

  defp code(result, strict?) do
    cond do
      Enum.any?(
        ~w(missing_capabilities unknown_capabilities ungraded_keys unknown_resources
           unknown_coverage_keys ungradeable),
        &(result[&1] != [])
      ) ->
        3

      result["states_nothing"] ->
        3

      result["scope_creep"] != [] ->
        2

      strict? and not result["scope_creep_known"] ->
        2

      result["remaining_work"] != [] ->
        1

      true ->
        0
    end
  end

  defp capabilities(contract, probes) do
    required = contract |> Map.get("requires", []) |> List.wrap() |> Enum.map(&to_string/1)
    {known, unknown} = Enum.split_with(required, &Map.has_key?(probes, &1))
    {known |> Enum.reject(&available?(probes[&1])) |> Enum.sort(), Enum.sort(unknown)}
  end

  defp available?(probe) when is_boolean(probe), do: probe
  defp available?({m, f, a}), do: apply(m, f, a) not in [nil, false, ""]
  defp available?(fun) when is_function(fun, 0), do: fun.() not in [nil, false, ""]

  defp order_dependent_work(criterion) do
    %{
      "criterion" => criterion,
      "reason" =>
        "a test-isolation defect: it fails beside the other scenarios and passes alone. " <>
          "Fix the test's isolation (state it leaks or relies on), not the code under test"
    }
  end

  defp scenarios(contract, verdicts) do
    verdicts = verdicts || %{}

    contract
    |> Map.get("scenarios", [])
    |> List.wrap()
    |> Enum.map(fn scenario -> scenario_verdict(scenario, verdicts) end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> then(&Map.merge(%{passed: [], failed: [], ungradeable: []}, &1))
  end

  defp scenario_verdict(%{"id" => id}, verdicts) when is_binary(id) do
    criterion = "scenario:#{id}"

    case Map.get(verdicts, id, {:ungradeable, "not run"}) do
      :passed -> {:passed, criterion}
      {:failed, reason} -> {:failed, %{"criterion" => criterion, "reason" => reason}}
      {:ungradeable, reason} -> {:ungradeable, %{"criterion" => criterion, "reason" => reason}}
    end
  end

  defp scenario_verdict(_scenario, _verdicts),
    do:
      {:ungradeable,
       %{"criterion" => "scenario:<unnamed>", "reason" => "a scenario in contract.yaml has no id"}}

  @doc """
  Grades `change` under `settings`: runs its scenarios unless a required
  capability is missing, records their verdicts, and evaluates. `opts` are
  the task's switches; `:runner` stands in for `System.cmd("mix", ...)`.
  """
  @spec grade(String.t(), keyword(), keyword()) :: {map(), 0..3}
  def grade(change, settings, opts \\ []) do
    dir = ChangeFiles.dir(settings, change)
    contract = ChangeFiles.contract!(dir)
    probes = settings[:capabilities]
    previous = ChangeFiles.previous_grade(settings, change)

    {verdicts, isolation} =
      case capabilities(contract, probes) do
        {[], []} ->
          scenario_opts = Keyword.take(settings, [:root, :app, :trees, :parallel, :solo_task])

          Scenarios.run(
            dir,
            contract,
            scenario_opts ++
              Keyword.take(opts, [:isolate, :isolate_limit, :runner]) ++
              [previous_passed: for({id, "passed"} <- previous, do: id)]
          )

        _ ->
          {%{}, %{order_dependent: [], unconfirmed: []}}
      end

    ChangeFiles.record_grade(settings, change, previous, verdicts)
    actual = Keyword.get_lazy(opts, :actual, fn -> state(settings) end)
    resources = settings |> domains() |> Facts.resources()

    evaluate(
      change,
      contract,
      actual,
      ChangeFiles.baseline(dir),
      strict: opts[:strict] == true,
      order_dependent_is_work: opts[:order_dependent_is_work] == true,
      capabilities: probes,
      scenario_verdicts: verdicts,
      order_dependent: isolation.order_dependent,
      unconfirmed: isolation.unconfirmed,
      foreign_claims: ChangeFiles.foreign_claims(settings, change),
      implicit: Implicit.ids(settings[:implicit], resources, actual),
      changed_paths: changed_paths(contract, settings, opts),
      coverage: coverage(contract, settings),
      escape_hatches: resources |> Enum.map(&elem(&1, 1)) |> EscapeHatches.list(),
      baseline_age_days: ChangeFiles.baseline_age_days(dir)
    )
    |> untouched({change, dir, contract}, settings, opts)
  end

  defp coverage(contract, settings) do
    if settings[:coverage_registry] && contract["coverage_keys"],
      do: settings[:coverage_registry].keys(settings[:root])
  end

  # `--base`, by default the project's base ref (`verification/FR-1220`).
  defp changed_paths(contract, settings, opts) do
    if Creep.non_goal_paths(contract) != [] do
      root = settings[:root]

      with {:ok, changes} <- Gatehouse.Base.changes(root, opts[:base] || Gatehouse.Base.ref(root)),
           do: {:ok, Enum.map(changes, &elem(&1, 1))}
    end
  end

  # `verification/FR-1309`: with `--base`, a change whose only reason it
  # cannot grade is a missing capability, and that the diff from the base
  # does not touch, is a warning and exit 0.
  defp untouched({result, 3}, {change, dir, contract}, settings, opts) do
    missing = result["missing_capabilities"]

    stripped = %{
      result
      | "missing_capabilities" => [],
        "ungradeable" => Enum.reject(result["ungradeable"], &(&1["reason"] == "not run"))
    }

    with base when is_binary(base) <- opts[:base],
         [_ | _] <- missing,
         true <- code(stripped, opts[:strict] == true) != 3,
         {:ok, changes} <- Gatehouse.Base.changes(settings[:root], base),
         guarded = guarded(settings, dir, contract),
         false <- Enum.any?(changes, fn {_kind, path} -> touches?(path, guarded) end) do
      warning =
        "warning: #{change} cannot be graded here, missing: #{Enum.join(missing, ", ")}; " <>
          "the diff does not touch it"

      {Map.put(result, "untouched_warning", warning), 0}
    else
      _ -> {result, 3}
    end
  end

  defp untouched(graded, _change, _settings, _opts), do: graded

  defp guarded(settings, dir, contract) do
    root = settings[:root]

    tests =
      for %{"test" => test} when is_binary(test) <- List.wrap(contract["scenarios"]),
          do: Path.expand(test, dir)

    names =
      for %{"module" => name} when is_binary(name) <- List.wrap(contract["resources"]), do: name

    sources =
      for domain <- domains(settings),
          module <- Ash.Domain.Info.resources(domain),
          inspect(module) in names,
          source = module.__info__(:compile)[:source],
          do: to_string(source)

    {relative(dir, root), Enum.map(tests ++ sources, &relative(&1, root))}
  end

  defp relative(path, root), do: Path.relative_to(Path.expand(path), Path.expand(root))

  defp touches?(path, {dir, files}),
    do: path == dir or String.starts_with?(path, dir <> "/") or path in files

  @doc "Writes the change's `.baseline.json` from `actual`, returning its path."
  @spec snapshot(String.t(), keyword(), map()) :: Path.t()
  def snapshot(change, settings, actual) do
    path = Path.join(ChangeFiles.dir(settings, change), ".baseline.json")
    File.write!(path, Gatehouse.OpenSpec.AshVerify.Output.pretty(actual))
    path
  end
end

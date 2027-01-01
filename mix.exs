# `mix gatehouse.step NAME --format json` keeps the dependency compile off stdout.
Code.require_file("packages/gatehouse/priv/mix/step_alias.exs", __DIR__)
Code.require_file("packages/gatehouse/priv/mix/gate_slot.exs", __DIR__)
Code.require_file("ops/scripts/prepare_deps.exs", __DIR__)
Code.require_file("packages/lagrange_loop/priv/mix/loop_alias.exs", __DIR__)

defmodule Lagrange.Workspace.MixProject do
  use Mix.Project

  alias Gatehouse.GateSlot

  def project do
    [
      app: :lagrange_workspace,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: ["lib"],
      deps: deps(),
      aliases: aliases()
    ]
  end

  def cli do
    [
      preferred_envs: [
        precommit: :test,
        check: :test,
        "gates.check": :test,
        "docs.rules": :test,
        fix: :test,
        "gatehouse.heavy": :test,
        "test.lanes": :test,
        "test.affected": :test,
        "test.quarantine": :test,
        "test.durations": :test,
        "test.contracts": :test,
        "test.tiers": :test,
        "test.live": :test,
        "lagrange.focus": :test,
        "openspec.check": :test
      ]
    ]
  end

  defp deps do
    packages =
      for mix <- Path.wildcard("packages/*/mix.exs"),
          name = mix |> Path.dirname() |> Path.basename(),
          do: {String.to_atom(name), path: Path.dirname(mix), runtime: false}

    [
      {:lagrange_ops, path: "ops", only: [:dev, :test], runtime: false, env: Mix.env()},
      {:igniter, "~> 0.6", runtime: false},
      {:sobelow, "~> 0.13", only: [:dev, :test], runtime: false},
      {:mix_audit, "~> 2.1", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      {:stream_data, "~> 1.0"},
      {:plug, "~> 1.15"},
      {:lazy_html, ">= 0.1.0"},
      {:bandit, "~> 1.5", runtime: false}
    ] ++ packages
  end

  defp aliases do
    [
      setup: [&install_git_hooks/1, &install_merge_driver/1, "deps.get"],
      "deps.loadpaths": &keep_consolidated/1,
      precommit: [&prepare_deps/1, GateSlot.alias("gatehouse.run precommit")],
      check: [&prepare_deps/1, GateSlot.alias("gatehouse.run prepush", heavy: true)],
      "gates.check": ["gatehouse.table", "ops.gate_freeze"],
      "docs.rules": ["gatehouse.doc_rules"],
      fix: ["gatehouse.fix"],
      "test.lanes": GateSlot.alias("gatehouse.lanes", heavy: true),
      "test.affected": ["gatehouse.door test.affected", "gatehouse.affected"],
      "test.quarantine": ["gatehouse.quarantine"],
      "test.durations": ["gatehouse.durations"],
      "test.contracts": ["gatehouse.door test.contracts", "gatehouse.lanes --set contracts"],
      "test.tiers": ["gatehouse.door test.tiers", "gatehouse.lanes --set tiers"],
      "test.live": ["gatehouse.door test.live", "gatehouse.lanes --set live"],
      "openspec.check": ["gatehouse.door openspec.check --kind light", "openspec.check"],
      "gatehouse.handback": GateSlot.alias("gatehouse.handback", heavy: true),
      mutate: ["gatehouse.mutate"],
      "openspec.ids.check": ["gatehouse.openspec.ids"],
      "openspec.status.check": ["gatehouse.openspec.status"],
      "openspec.id.next": ["gatehouse.openspec.id_next"]
    ] ++
      for({name, step} <- Gatehouse.StepAlias.aliases(), do: {name, [&prepare_deps/1, step]}) ++
      Lagrange.Loop.MixAlias.aliases()
  end

  # testing/FR-1068: a linked worktree's deps/ is brought to the lock before Mix loads it.
  defp prepare_deps(_args), do: Ops.PrepareDeps.run(__DIR__)

  # testing/FR-1053: compiling a path dependency deletes the root's consolidated
  # protocols (Mix 1.20.4), so every root command consolidated them all again.
  defp keep_consolidated(args) do
    path = Mix.Project.consolidation_path()
    kept = "#{path}.#{System.pid()}"
    moved? = File.rename(path, kept) == :ok

    try do
      Mix.Task.run("deps.loadpaths", args)
    after
      if moved?, do: File.exists?(path) or File.rename(kept, path)
      File.rm_rf(kept)
    end
  end

  defp install_git_hooks(_args) do
    case System.cmd("git", ["config", "core.hooksPath", "packages/gatehouse/priv/githooks"],
           stderr_to_stdout: true
         ) do
      {_, 0} -> Mix.shell().info("git core.hooksPath -> packages/gatehouse/priv/githooks")
      {output, status} -> Mix.shell().info("could not set core.hooksPath (#{status})\n" <> output)
    end
  end

  defp install_merge_driver(_args) do
    driver = "elixir ops/scripts/bookkeeping_merge.exs %O %A %B %P %L"

    for {key, value} <- [name: "ceilings and baselines by row key", driver: driver] do
      System.cmd("git", ["config", "merge.bookkeeping.#{key}", value], stderr_to_stdout: true)
    end

    Mix.shell().info("git merge.bookkeeping -> #{driver}")

    # coding-loop/FR-358: tasks.md checkboxes and generated snapshots. The
    # values match Gatehouse.MergeDrivers.config/1, which mix.exs cannot load.
    # coding-loop/FR-961: rehearsal records, the side that names the merged tree.
    tasks = "elixir packages/gatehouse/priv/tasks_merge.exs %O %A %B %P %L"
    record = "elixir packages/gatehouse/priv/record_merge.exs %O %A %B %P"
    regenerate = "elixir packages/gatehouse/priv/regenerate_merge.exs %O %A %B"

    for {key, value} <- [
          {"merge.tasks.name", "tasks.md checkboxes, the ticked side"},
          {"merge.tasks.driver", tasks},
          {"merge.regenerate.name", "generated files, rewritten by their writer after the merge"},
          {"merge.regenerate.driver", regenerate},
          {"merge.record.name", "generated records, the side that names the merged tree"},
          {"merge.record.driver", record},
          {"merge.po.name", "gettext catalogs, by msgctxt and msgid"},
          {"merge.po.driver", "elixir packages/gatehouse/priv/po_merge.exs %O %A %B %P %L"}
        ] do
      System.cmd("git", ["config", key, value], stderr_to_stdout: true)
    end

    Mix.shell().info(
      "git merge.tasks -> #{tasks}; merge.regenerate -> #{regenerate}; merge.record -> #{record}"
    )
  end
end

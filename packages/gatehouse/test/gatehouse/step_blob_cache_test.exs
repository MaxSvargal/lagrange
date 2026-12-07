defmodule Gatehouse.StepBlobCacheTest do
  @moduledoc """
  `gates/FR-071`, `gates/FR-072`: a gate step reuses what it judged on the
  blobs and inputs a change leaves alone, across the worktrees of a repository;
  `gates/FR-073`: `mix prepush --all` reuses none of it.
  """
  # Sync: node_global -- it clears the node's one cache table, as a run in a new worktree starts.
  use ExUnit.Case, async: false

  # protects: gates/FR-071, a source rule matches only the blobs no worktree of the repository matched under its rule set
  # guards: a cache kept per worktree, and a key without the rule modules' hash

  alias Gatehouse.{Gates, GitFixture, SourceCache, SourceRules}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @files for i <- 1..20, into: %{}, do: {"lib/f#{i}.ex", "defmodule F#{i} do\nend\n"}
  @todo "defmodule F7 do\n  # TODO\nend\n"

  defp worktrees(tmp) do
    main = Path.join(tmp, "main")
    lane = Path.join(tmp, "lane")
    File.mkdir_p!(main)

    GitFixture.repo!(
      main,
      Map.merge(@files, %{".gitignore" => "/_build/\n", "docs/a.md" => "a\n"})
    )

    GitFixture.git!(main, ["worktree", "add", "-q", "-b", "lane", lane])
    {main, lane}
  end

  # A rule module whose one rule forbids `TODO` under `lib/` and adds each
  # source it matches to `counter`; `version` changes its hash alone. Its name
  # is unique across runs, so no earlier run's scan in the build's store serves it.
  defp rules(counter) do
    module = Module.concat(__MODULE__, "Rules" <> Base.encode16(:crypto.strong_rand_bytes(8)))
    :persistent_term.put(module, counter)
    on_exit(fn -> :persistent_term.erase(module) end)
    compile_rules(module, 1)
  end

  defp compile_rules(module, version) do
    :code.purge(module)
    :code.delete(module)

    Code.compile_string("""
    defmodule #{inspect(module)} do
      def version, do: #{version}

      def rules do
        counter = :persistent_term.get(__MODULE__)
        todo = Gatehouse.SourceRules.text("TODO")

        matcher = fn source ->
          Agent.update(counter, &[source | &1])
          todo.(source)
        end

        [Gatehouse.SourceRules.forbids("no_todo", "lib/**/*.ex", matcher, "no TODO in lib")]
      end
    end
    """)

    module
  end

  # One gate's run of the rules over `root`: its findings and the sources it matched.
  defp run(root, module, counter) do
    Agent.update(counter, fn _ -> [] end)
    Gatehouse.Config.put_scoped(:root, root)
    found = SourceRules.findings([module], root, config_root: root)
    :ok = SourceCache.save()
    {Enum.sort(Enum.map(found, &{&1.file, &1.line})), Agent.get(counter, & &1)}
  end

  defp forget, do: :ets.match_delete(SourceCache, {:_, :_, :_})

  @tag scenario: "gates/FR-071/S1"
  test "a one-file change in another worktree matches that file alone and judges as a cold run",
       %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    counter = start_supervised!({Agent, fn -> [] end})
    module = rules(counter)

    {[], matched} = run(main, module, counter)
    assert length(matched) == 20

    shared = Path.join([main, ".git", "gatehouse", "source_cache"])
    assert [_ | _] = names = File.ls!(shared)
    forget()
    for name <- names, do: File.rm(Path.join(SourceCache.store(), name))

    GitFixture.put!(lane, "lib/f7.ex", @todo)
    GitFixture.commit!(lane, "todo")
    {warm, matched} = run(lane, module, counter)
    assert matched == [@todo]
    assert warm == [{"lib/f7.ex", 2}]

    Gatehouse.Config.put_scoped(:cache_dir, Path.join(tmp, "cold"))
    forget()
    {cold, matched} = run(lane, module, counter)
    assert length(matched) == 20
    assert cold == warm
  end

  @tag scenario: "gates/FR-071/S2"
  test "a changed rule module matches every file again", %{tmp_dir: tmp} do
    {main, _lane} = worktrees(tmp)
    counter = start_supervised!({Agent, fn -> [] end})
    module = rules(counter)

    {[], first} = run(main, module, counter)
    assert length(first) == 20
    assert {[], []} = run(main, module, counter)

    compile_rules(module, 2)
    {[], again} = run(main, module, counter)
    assert Enum.sort(again) == Enum.sort(first)
  end

  @tag scenario: "gates/FR-073/S1"
  test "mix prepush --all judges a stale scan cold, drops the held pass and names a key miss",
       %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    counter = start_supervised!({Agent, fn -> [] end})
    module = rules(counter)

    GitFixture.put!(lane, "lib/f7.ex", @todo)
    GitFixture.commit!(lane, "todo")
    other = Path.join(tmp, "other")
    GitFixture.git!(main, ["worktree", "add", "-q", "-b", "other", other, "lane"])

    assert {[{"lib/f7.ex", 2}], _matched} = run(lane, module, counter)

    for {key, tag, _lines} <-
          :ets.match_object(SourceCache, {{{SourceRules, :_, :_}, :_}, :_, :_}),
        do: :ets.insert(SourceCache, {key, tag, []})

    assert {[], []} = run(lane, module, counter)

    gate = fn root, opts ->
      Gatehouse.Config.put_scoped(:root, root)

      step = %{
        Gatehouse.Steps.step(:source_rules)
        | needs: [],
          run: fn _argv -> SourceRules.main([module], root, config_root: root) end
      }

      [result] =
        Gates.run_with_ledger(
          [step],
          Path.join(root, "_build/prepush.passed"),
          [root: root] ++ opts
        )

      result
    end

    store = Gatehouse.StepKey.store(main)
    assert gate.(lane, []).status == :ok
    assert [_key] = File.ls!(store)

    Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_ALL" => "1"})
    result = gate.(other, all: true)

    assert result.status == :failed
    assert result.message =~ ~r/\Akey miss: source_rules failed on key \w+, which held a pass/
    assert result.message =~ "lib/f7.ex:2"
    assert File.ls!(store) == []
  end

  @tag scenario: "gates/FR-072/S1"
  test "a commit outside the registries' paths reuses its pass without running it",
       %{tmp_dir: tmp} do
    {main, lane} = worktrees(tmp)
    marker = Path.join(tmp, "marker")

    step = %{
      Gatehouse.Steps.step(:registries)
      | paths: ["lib/**", ".gatehouse.exs"],
        run: fn _argv -> File.write!(marker, "ran\n", [:append]) end
    }

    gate = fn root ->
      [result] =
        Gates.run_with_ledger([step], Path.join(root, "_build/prepush.passed"), root: root)

      result.status
    end

    gate.(lane)
    assert File.read!(marker) == "ran\n"

    File.write!(Path.join(main, "docs/a.md"), "edited\n")
    GitFixture.commit!(main, "docs")
    assert gate.(main) == :cached
    assert File.read!(marker) == "ran\n"

    GitFixture.put!(main, "lib/f1.ex", "defmodule F1 do\n  def a, do: 1\nend\n")
    GitFixture.commit!(main, "lib")
    gate.(main)
    assert File.read!(marker) == "ran\nran\n"
  end
end

defmodule Gatehouse.SourceRules.ProjectRulesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.SourceRules.{
    AshWay,
    OutsideCalls,
    OwnerLookup,
    StageKills,
    Telemetry,
    TestHygiene
  }

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Events do
    def events, do: [[:app, :done], [:app, :step, :stop]]
  end

  defmodule Rows do
    def rules,
      do: [
        %{name: :nap, trees: :tests, instead: "Kit.wait/1", hint: "on the event", anchor: "wait"}
      ]

    def findings(source, names \\ [:nap]) do
      for {text, n} <- source |> String.split("\n") |> Enum.with_index(1),
          :nap in names,
          text =~ "Nap.take(",
          do: %{rule: :nap, line: n}
    end

    def added_lines(_diff), do: %{}
  end

  # Rows whose hits follow a word kept outside their code, as a builder list
  # in the project's settings is, and which name that word as `cache_key/0`.
  defmodule KeyedRows do
    def rules,
      do: [%{name: :word, trees: :tests, instead: "Kit.w/1", hint: "for it", anchor: "w"}]

    def cache_key, do: :persistent_term.get({__MODULE__, :word})

    def findings(source, names \\ [:word]) do
      for {text, n} <- source |> String.split("\n") |> Enum.with_index(1),
          :word in names,
          text =~ cache_key(),
          do: %{rule: :word, line: n}
    end

    def added_lines(_diff), do: %{}
  end

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp config(dir, seams, extra) do
    put(dir, "seams.exs", inspect(seams))

    [lib: "lib/**/*.ex", tests: "pkgs/*/test/**/*.exs", seams: Path.join(dir, "seams.exs")] ++
      extra
  end

  defp findings(module, config, dir, name),
    do: for(%{name: ^name, check: check} <- module.rules(config), f <- check.(dir), do: f)

  defp files(found), do: found |> Enum.map(& &1.file) |> Enum.sort()

  describe "AshWay" do
    @tag subject: "Gatehouse.SourceRules.AshWay.rules/raw-ecto-outside-its-seam"
    test "a Repo call outside the seams row is named, a permitted file that stopped is stale",
         %{tmp_dir: dir} do
      config = config(dir, %{"raw_ecto" => %{"lib/b.ex" => "why", "lib/c.ex" => "gone"}}, [])
      put(dir, "lib/a.ex", "defmodule A do\n  def f(q), do: App.Repo.all(q)\nend\n")
      put(dir, "lib/b.ex", "defmodule B do\n  def f(q), do: App.Repo.all(q)\nend\n")
      put(dir, "lib/c.ex", "defmodule C do\n  def f, do: App.Repo.config()\nend\n")

      found = findings(AshWay, config, dir, "raw_ecto")

      assert files(found) == ["lib/a.ex", "lib/c.ex"]
      assert Enum.find(found, &(&1.file == "lib/a.ex")).message =~ dir
    end

    @tag subject: "Gatehouse.SourceRules.AshWay.rules/read-then-filter"
    test "an Ash read filtered in memory is named", %{tmp_dir: dir} do
      config = config(dir, %{}, [])

      put(
        dir,
        "lib/a.ex",
        "defmodule A do\n  def f(q), do: q |> Ash.read!() |> Enum.filter(& &1)\nend\n"
      )

      put(dir, "lib/b.ex", "defmodule B do\n  def f(l), do: Enum.filter(l, & &1)\nend\n")

      assert files(findings(AshWay, config, dir, "read_then_filter")) == ["lib/a.ex"]
    end
  end

  describe "AshWay's AST scans" do
    @tag subject: "Gatehouse.SourceRules.AshWay.raw?/each-shape-it-claims"
    test "raw Ecto: each shape it claims, and prose not" do
      assert AshWay.raw?("App.Repo.all(from(r in \"t\", select: r.id))")
      assert AshWay.raw?("alias App.Repo\nRepo.update_all(q, set: [a: 1])")
      assert AshWay.raw?("import Ecto.Query, only: [from: 2]")
      assert AshWay.raw?("Ecto.Query.exclude(q, :select)")
      assert AshWay.raw?("Ecto.Adapters.SQL.query(App.Repo, \"UPDATE t\", [])")
      assert AshWay.raw?("App.Resource.repo().all(from(r in \"t\", select: r.id))")
      assert AshWay.raw?("q |> App.Resource.repo().delete_all()")

      refute AshWay.raw?("App.Repo.config() |> Keyword.fetch!(:database)")
      refute AshWay.raw?("if App.Repo.in_transaction?(), do: :nested")
      refute AshWay.raw?("if App.Resource.repo().in_transaction?(), do: :nested")
      refute AshWay.raw?("@moduledoc \"use `Repo.all/1` and `import Ecto.Query`\"")
      refute AshWay.raw?("# App.Repo.delete_all(q)\n:ok")
      refute AshWay.raw?("Ash.read!(Resource)")
    end

    @tag subject: "Gatehouse.SourceRules.AshWay.read_then_filter?/each-shape-it-claims"
    test "read then filter: each shape it claims, and prose not" do
      assert AshWay.read_then_filter?(
               "R |> Ash.read!(authorize?: false) |> Enum.filter(& &1.live)"
             )

      assert AshWay.read_then_filter?("q |> Ash.read!() |> Enum.sort_by(& &1.at) |> hd()")
      assert AshWay.read_then_filter?("Enum.reject(Ash.read!(R), &is_nil(&1.ref))")

      assert AshWay.read_then_filter?(
               "App.Engine.list_threads!(scope: s) |> Enum.find(&(&1.id == id))"
             )

      assert AshWay.read_then_filter?("Enum.count(Tenancy.list_tenants!(opts), & &1.active)")

      refute AshWay.read_then_filter?("R |> Ash.read!() |> Enum.map(& &1.id)")
      refute AshWay.read_then_filter?("rows = Ash.read!(R)\nEnum.filter(rows, & &1.live)")
      refute AshWay.read_then_filter?("R |> Ash.Query.filter(live) |> Ash.read!()")
    end
  end

  describe "OutsideCalls" do
    @tag subject: "Gatehouse.SourceRules.OutsideCalls.rules/req-outside-the-seam"
    test "a Req call outside the seam is named, and a seam that stopped calling Req", %{
      tmp_dir: dir
    } do
      config = config(dir, %{}, http: {App.Http, "lib/http.ex"})
      put(dir, "lib/a.ex", "defmodule A do\n  def f(u), do: Req.get(u)\nend\n")
      put(dir, "lib/http.ex", "defmodule App.Http do\n  def f(u), do: u\nend\n")

      assert [%{file: "lib/a.ex", message: message}] =
               findings(OutsideCalls, config, dir, "req_through_http")

      assert message =~ "App.Http"
      assert [%{file: "lib/http.ex"}] = findings(OutsideCalls, config, dir, "http_calls_req")
    end

    @tag subject: "Gatehouse.SourceRules.OutsideCalls.rules/unconfigured"
    test "without http: there are no rules", %{tmp_dir: dir} do
      assert OutsideCalls.rules(config(dir, %{}, [])) == []
    end
  end

  describe "StageKills" do
    @tag subject: "Gatehouse.SourceRules.StageKills.rules/every-stage-killed"
    test "killing every stage is named, killing one is not", %{tmp_dir: dir} do
      config =
        config(dir, %{},
          stages: [
            runner: App.StageRunner,
            supervisor: App.StageSupervisor,
            stop: "App.Test.stop"
          ]
        )

      put(dir, "pkgs/a/test/all_test.exs", """
      defmodule AllTest do
        test "x" do
          for pid <- StageRunner.processes(), do: Process.exit(pid, :kill)
        end
      end
      """)

      put(dir, "pkgs/a/test/each_test.exs", """
      defmodule EachTest do
        test "x" do
          Enum.each(Task.Supervisor.children(App.StageSupervisor), &Process.exit(&1, :kill))
        end
      end
      """)

      put(dir, "pkgs/a/test/one_test.exs", """
      defmodule OneTest do
        test "x", %{pid: pid}, do: Process.exit(pid, :kill)
      end
      """)

      found = findings(StageKills, config, dir, "stage_kills_scoped")

      assert files(found) == ["pkgs/a/test/all_test.exs", "pkgs/a/test/each_test.exs"]
      assert Enum.all?(found, &(&1.line == 3 and &1.message =~ "App.Test.stop(stage_owner)"))
    end
  end

  describe "Telemetry" do
    @tag subject: "Gatehouse.SourceRules.Telemetry.rules/undeclared-event"
    test "an event no declaring module lists is named", %{tmp_dir: dir} do
      config = config(dir, %{"telemetry_declared" => [Events]}, [])

      put(dir, "lib/a.ex", """
      defmodule A do
        def f(step) do
          :telemetry.execute([:app, :done], %{})
          :telemetry.execute([:app, step, :stop], %{})
          :telemetry.execute([:app, :gone], %{})
        end
      end
      """)

      assert [%{file: "lib/a.ex", line: 5}] =
               findings(Telemetry, config, dir, "telemetry_declared")
    end

    @tag subject: "Gatehouse.SourceRules.Telemetry.rules/uncompiled-declarer"
    test "a declaring module that is not compiled is named", %{tmp_dir: dir} do
      config = config(dir, %{"telemetry_declared" => [App.Missing]}, [])

      assert [%{file: "_build", message: message}] =
               findings(Telemetry, config, dir, "telemetry_declared")

      assert message =~ "App.Missing"
    end

    @tag subject: "verification/FR-1164/S2"
    test "a module only a removed app's build directory holds is not loaded", %{tmp_dir: dir} do
      config = config(dir, %{"telemetry_declared" => [App.StaleEvents]}, [])
      ebin = Path.join(dir, "_build/#{Mix.env()}/lib/renamed_away/ebin")
      File.mkdir_p!(ebin)

      [{module, beam}] =
        Code.compile_string("defmodule App.StaleEvents, do: def(events, do: [])")

      :code.purge(module)
      :code.delete(module)
      File.write!(Path.join(ebin, "Elixir.App.StaleEvents.beam"), beam)

      assert [%{file: "_build", message: message}] =
               findings(Telemetry, config, dir, "telemetry_declared")

      assert message =~ "App.StaleEvents"
    end
  end

  describe "OwnerLookup" do
    setup %{tmp_dir: dir} do
      %{
        config:
          config(dir, %{"owner_lookup_confined" => ["lib/owner.ex"]},
            owner: [module: App.Owner, file: "lib/owner.ex", key: :app_owner]
          )
      }
    end

    @tag subject: "Gatehouse.SourceRules.OwnerLookup.rules/confined-and-test-only"
    test "a lookup confined to the test branch holds", %{tmp_dir: dir, config: config} do
      put(dir, "lib/owner.ex", """
      defmodule App.Owner do
        if Mix.env() == :test do
          def lookup, do: Process.get(:"$callers")
        else
          def lookup, do: nil
        end
      end
      """)

      assert findings(OwnerLookup, config, dir, "owner_lookup_confined") == []
      assert findings(OwnerLookup, config, dir, "owner_lookup_test_only") == []
    end

    @tag subject: "Gatehouse.SourceRules.OwnerLookup.rules/read-outside-test"
    test "a walk elsewhere, a non-nil prod lookup and a read outside test are named", %{
      tmp_dir: dir,
      config: config
    } do
      put(dir, "lib/owner.ex", """
      defmodule App.Owner do
        if Mix.env() == :test do
          def lookup, do: Process.get(:"$callers")
        else
          def lookup, do: self()
        end
      end
      """)

      put(dir, "lib/a.ex", "defmodule A do\n  def f, do: Process.get(:\"$callers\")\nend\n")
      put(dir, "lib/b.ex", "defmodule B do\n  def f, do: App.Owner.lookup()\nend\n")
      put(dir, "lib/c.ex", "defmodule C do\n  def f, do: Process.get(:app_owner)\nend\n")

      assert files(findings(OwnerLookup, config, dir, "owner_lookup_confined")) == ["lib/a.ex"]

      assert files(findings(OwnerLookup, config, dir, "owner_lookup_test_only")) ==
               ["lib/b.ex", "lib/c.ex", "lib/owner.ex"]
    end
  end

  describe "TestHygiene" do
    defp hygiene(dir, seams),
      do: config(dir, seams, hygiene: [rows: Rows, practices: "doc.md", since: "a-change"])

    @tag subject: "Gatehouse.SourceRules.TestHygiene.rules/added-hit-refused"
    test "an added hit is refused with the row's replacement, a permitted one is not", %{
      tmp_dir: dir
    } do
      config = hygiene(dir, %{"nap" => %{"pkgs/a/test/ok_test.exs" => "the nap is the subject"}})
      put(dir, "pkgs/a/test/a_test.exs", "x = 1\nNap.take(1)\n")
      put(dir, "pkgs/a/test/ok_test.exs", "Nap.take(1)\n")

      assert [%{file: "pkgs/a/test/a_test.exs", line: 2, message: message}] =
               findings(TestHygiene, config, dir, "nap")

      assert message == "use Kit.wait/1 on the event (doc.md#wait)"
      assert findings(TestHygiene, config, dir, "hygiene_permitted") == []
    end

    @tag subject: "Gatehouse.SourceRules.TestHygiene.rules/stale-permit-and-ceiling"
    test "a permit that no longer matches is stale, and hits over a ceiling are reported", %{
      tmp_dir: dir
    } do
      config = hygiene(dir, %{"nap" => %{"pkgs/a/test/gone_test.exs" => "was a nap"}})
      put(dir, "pkgs/a/test/gone_test.exs", "x = 1\n")
      put(dir, "pkgs/a/test/a_test.exs", "Nap.take(1)\nNap.take(2)\n")
      put(dir, "pkgs/a/test.ceiling", "hygiene_nap 1\n")

      assert [%{file: "pkgs/a/test/gone_test.exs"}] =
               findings(TestHygiene, config, dir, "hygiene_permitted")

      assert [%{file: "pkgs/a/test.ceiling", report: true, message: "hygiene_nap 2 > 1" <> _}] =
               findings(TestHygiene, config, dir, "hygiene_ceiling")
    end

    @tag subject: "Gatehouse.SourceRules.TestHygiene.lower/2"
    test "lower/2 lowers a ceiling to its count and seeds a missing one", %{tmp_dir: dir} do
      put(dir, "seams.exs", "%{}")

      put(dir, ".gatehouse.exs", """
      [source_rules: [tests: "pkgs/*/test/**/*.exs", seams: #{inspect(Path.join(dir, "seams.exs"))},
        hygiene: [rows: #{inspect(Rows)}, since: "a-change"]]]
      """)

      put(dir, "pkgs/a/test/a_test.exs", "Nap.take(1)\n")
      put(dir, "pkgs/a/test.ceiling", "hygiene_nap 3\n")
      put(dir, "pkgs/b/test/b_test.exs", "Nap.take(1)\n")

      assert TestHygiene.lower(dir) == ["pkgs/a/test.ceiling"]
      assert File.read!(Path.join(dir, "pkgs/a/test.ceiling")) == "hygiene_nap 1\n"

      assert TestHygiene.lower(dir, seed: true) == ["pkgs/b/test.ceiling"]

      assert File.read!(Path.join(dir, "pkgs/b/test.ceiling")) =~
               "hygiene_nap 1 # change: a-change"
    end

    @tag subject: "Gatehouse.SourceRules.TestHygiene.rules/cache-key-rescans"
    test "a changed cache_key/0 of the rows rescans a file whose content did not change", %{
      tmp_dir: dir
    } do
      config = config(dir, %{}, hygiene: [rows: KeyedRows, practices: "doc.md", since: "c"])
      put(dir, "pkgs/a/test/a_test.exs", "x = Alpha.build()\ny = Beta.build()\n")
      on_exit(fn -> :persistent_term.erase({KeyedRows, :word}) end)

      :persistent_term.put({KeyedRows, :word}, "Alpha")
      assert [%{line: 1}] = findings(TestHygiene, config, dir, "word")

      :persistent_term.put({KeyedRows, :word}, "Beta")
      assert [%{line: 2}] = findings(TestHygiene, config, dir, "word")
    end
  end
end

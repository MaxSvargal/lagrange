defmodule Lagrange.Promoted.ScaffoldGeneratedAppTestsOnTheKit.GeneratedTestFormsTest do
  @moduledoc """
  Promoted out of the archived change scaffold-generated-app-tests-on-the-kit.

  `testing/FR-058` S1 to S5: every generator writes its test in the kit's
  forms, generated code reads the clock through the reader, the usage rules
  name the practices, and an upgrade leaves the app's tests alone.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../../..", __DIR__)
  @surface_module LagrangeTestKit
  @fixture Path.expand("fixtures/old_app.json", __DIR__)

  @router """
  defmodule ProbeWeb.Router do
    use ProbeWeb, :router

    pipeline :browser do
      plug :accepts, ["html"]
      plug :fetch_session
    end

    scope "/", ProbeWeb do
      pipe_through :browser

      live "/", HomeLive
    end
  end
  """

  @live """
  defmodule ProbeWeb.Live do
    @paths %{"home" => "/"}
  end
  """

  @page_data """
  defmodule ProbeWeb.PageData do
    def load(page, visitor_id) do
      %{page: page, errors: %{}, values: %{}}
    end
  end
  """

  @items ~w(accounts organizations owner_area cart contact subscriptions)

  @generators [
    {"entity", ["Note", "body:string", "--yes"]},
    {"field", ["Note", "title:string", "--yes"]},
    {"relation", ["Note", "jar", "--belongs-to", "Jar", "--yes"]},
    {"page", ["/notes", "--yes"]},
    {"operation",
     ["rename_note", "--entity", "Note", "--kind", "update", "--inputs", "body", "--yes"]},
    {"acceptance", ["adding_a_note", "--yes"]}
  ]

  @hygiene [
    sleep: ~r/Process\.sleep|:timer\.sleep/,
    polls: ~r/\bEventually\b|\bwait_until\b|\beventually\(|monotonic_time\([^)]*\)\s*\+/,
    put_env: ~r/Application\.(put_env|put_all_env|delete_env)/,
    os_env: ~r/System\.(put_env|delete_env)/,
    process_internals: ~r/:sys\.(get_state|replace_state)|:erlang\.trace|:dbg\./,
    wall_clock:
      ~r/\b(DateTime|NaiveDateTime)\.utc_now|Date\.utc_today|System\.(os_time|system_time)|:os\.system_time/,
    support_require: ~r/Code\.require_file/
  ]

  @wall_clock ~r/\b(DateTime|NaiveDateTime)\.utc_now|Date\.utc_today|System\.(os_time|system_time)|:os\.system_time/

  defp base do
    "probe"
    |> LagrangeGen.Base.files("live")
    |> Map.merge(%{
      "lib/probe_web/router.ex" => @router,
      "lib/probe_web/live.ex" => @live,
      "lib/probe_web/page_data.ex" => @page_data,
      "lib/probe_web/controllers/page_html/home.html.heex" => "<main>\n  <h1>Home</h1>\n</main>\n"
    })
  end

  defp sources(igniter) do
    igniter.rewrite
    |> Rewrite.sources()
    |> Enum.reduce(igniter.assigns[:test_files] || %{}, fn source, files ->
      Map.put(files, source.path, Rewrite.Source.get(source, :content))
    end)
  end

  @requires %{
    "organizations" => ["accounts"],
    "contact" => ["owner_area"],
    "subscriptions" => ["accounts"]
  }

  defp contribution(id) do
    project =
      Enum.reduce(
        Map.get(@requires, id, []),
        Igniter.Test.test_project(files: base()),
        fn required, acc ->
          acc
          |> Igniter.compose_task("lagrange_gen.gen." <> required, ["--yes"])
          |> Igniter.Test.apply_igniter!()
        end
      )

    project |> Igniter.compose_task("lagrange_gen.gen." <> id, ["--yes"]) |> sources()
  end

  defp generated do
    project =
      Enum.reduce(@generators, Igniter.Test.test_project(files: base()), fn {task, argv}, acc ->
        acc
        |> Igniter.compose_task("lagrange_gen.gen." <> task, argv)
        |> Igniter.Test.apply_igniter!()
      end)

    items =
      for id <- @items,
          {path, source} <- contribution(id),
          into: %{},
          do: {"#{id}:#{path}", source}

    rendered =
      for render <- ~w(plain live),
          {path, source} <- LagrangeGen.Plan.render(rich_plan(render), app: "probe"),
          into: %{},
          do: {"plan-#{render}:#{path}", source}

    igniter_scaffold =
      Igniter.Test.test_project() |> sources() |> Map.drop(Map.keys(base())) |> Map.keys()

    project
    |> sources()
    |> Map.new(fn {path, source} -> {"generators:" <> path, source} end)
    |> Map.merge(items)
    |> Map.merge(rendered)
    |> Map.reject(fn {key, _} -> path(key) in igniter_scaffold end)
  end

  defp rich_plan(render) do
    LagrangeGen.Plan.new(%{
      "render" => render,
      "items" => ["accounts", "organizations"],
      "entities" => [
        %{
          "name" => "Deal",
          "scope" => "organization",
          "traits" => %{
            "stages" => %{"field" => "stage", "closed" => ["won", "lost"]},
            "notes" => true,
            "assignee" => true,
            "files" => %{"field" => "contract", "types" => ["pdf"], "max_mb" => 1}
          },
          "fields" => [
            %{"name" => "title", "type" => "string", "required" => true},
            %{"name" => "stage", "type" => "choice", "values" => ~w(lead won lost)}
          ]
        },
        %{
          "name" => "Contact",
          "list" => %{"search" => true},
          "views" => [%{"name" => "Starred", "field" => "starred", "value" => true}],
          "fields" => [
            %{"name" => "name", "type" => "string"},
            %{"name" => "starred", "type" => "boolean"}
          ]
        }
      ],
      "pages" => [%{"path" => "/"}],
      "operations" => [
        %{"slug" => "add_deal", "entity" => "Deal", "kind" => "create", "inputs" => ["title"]},
        %{
          "slug" => "edit_deal",
          "entity" => "Deal",
          "kind" => "update",
          "inputs" => ["title"],
          "page" => "/deals/:id"
        },
        %{
          "slug" => "add_contact",
          "entity" => "Contact",
          "kind" => "create",
          "inputs" => ["name"]
        }
      ]
    })
  end

  defp tree do
    key = {__MODULE__, :tree}

    with nil <- :persistent_term.get(key, nil) do
      files = generated()
      :persistent_term.put(key, files)
      files
    end
  end

  defp path(key), do: key |> String.split(":", parts: 2) |> List.last()
  defp test_file?(key), do: String.ends_with?(path(key), "_test.exs")
  defp under_test?(key), do: String.starts_with?(path(key), "test/")

  defp internet_hosts(source) do
    for [_, host] <- Regex.scan(~r{https?://([^/\s"'>:]+)}, source),
        not (host in ["localhost", "127.0.0.1", "example.com", "www.example.com"] or
               String.ends_with?(host, [".example", ".test", ".invalid", ".example.com"])),
        do: host
  end

  describe "each generator's test" do
    @describetag scenario: "testing/FR-058/S1"

    test "uses the app's case with async: true, and the hygiene rules find nothing under test/" do
      files = tree()
      tests = Enum.filter(files, fn {key, _} -> under_test?(key) and test_file?(key) end)

      for origin <- ~w(generators owner_area cart contact subscriptions plan-live) do
        assert Enum.any?(tests, fn {key, _} -> String.starts_with?(key, origin <> ":") end),
               "#{origin} wrote no test"
      end

      cases =
        for {key, source} <- tests,
            not (source =~ ~r/^\s*use Probe(Web)?\.(Conn|Data)Case, async: true\b/m) or
              source =~ ~r/use ExUnit\.Case|async: false/,
            do: key

      assert cases == [],
             "tests not on the app's case with async: true:\n" <> Enum.join(cases, "\n")

      findings =
        for {key, source} <- files,
            under_test?(key),
            {rule, pattern} <- @hygiene,
            Regex.match?(pattern, source),
            do: "#{key}: #{rule}"

      hosts =
        for {key, source} <- files,
            under_test?(key),
            host <- internet_hosts(source),
            do: "#{key}: internet_host #{host}"

      assert findings ++ hosts == [], "hygiene findings:\n" <> Enum.join(findings ++ hosts, "\n")
    end
  end

  describe "the rows a generated test sets up" do
    @describetag scenario: "testing/FR-058/S2"

    test "come from seed!/3, and no entity, view, list, record or operation test calls a create action" do
      files = tree()

      seeded =
        for {key, source} <- files,
            test_file?(key),
            path(key) =~ ~r{/(operations|records|lists|views)/|content/note_test\.exs$},
            into: %{},
            do: {key, source}

      for kind <- ~w(operations records lists views content/note_test) do
        assert Enum.any?(seeded, fn {key, _} -> key =~ kind end), "no #{kind} test was written"
      end

      created =
        for {key, source} <- seeded,
            pattern <- [
              ~r/Ash\.create/,
              ~r/for_create\(/,
              ~r/Ash\.Seed\.seed!/,
              ~r/Samples\.seed!/,
              ~r/Teams\.create\(/,
              ~r/\.(add|create)_\w+\(/
            ],
            Regex.match?(pattern, source),
            do: "#{key}: #{Regex.source(pattern)}"

      assert created == [], "tests that set up rows by action:\n" <> Enum.join(created, "\n")

      unseeded =
        for {key, source} <- seeded,
            source =~ ~r/\brow!?\(|\bseed/ and not (source =~ ~r/\bseed!\(/),
            do: key

      assert unseeded == [], "tests that set up rows without seed!/3: #{inspect(unseeded)}"
    end
  end

  describe "the clock in generated code" do
    @describetag scenario: "testing/FR-058/S3"

    test "no generated source or LagrangeApp.Probe reads the wall clock; each reads LagrangeApp.Clock.now/0" do
      probe =
        [
          "packages/lagrange_app/lib/lagrange_app/probe.ex",
          "packages/lagrange_app/lib/lagrange_app/probe/**/*.ex"
        ]
        |> Enum.flat_map(&Path.wildcard(Path.join(@root, &1)))
        |> Map.new(&{"probe:" <> Path.relative_to(&1, @root), File.read!(&1)})

      read =
        for {key, source} <- Map.merge(tree(), probe),
            String.ends_with?(path(key), [".ex", ".exs"]),
            Regex.match?(@wall_clock, source),
            do: key

      assert read == [], "direct wall-clock reads:\n" <> Enum.join(read, "\n")

      assert Map.values(probe) |> Enum.join() =~ "LagrangeApp.Clock.now()",
             "LagrangeApp.Probe does not read LagrangeApp.Clock.now/0"

      assert Enum.any?(tree(), fn {key, source} ->
               String.starts_with?(path(key), "lib/") and source =~ "LagrangeApp.Clock.now()"
             end),
             "no generated source reads LagrangeApp.Clock.now/0"
    end
  end

  describe "the guides" do
    @describetag scenario: "testing/FR-058/S4"

    test "each has a Tests section naming each practice with its kit entry, in the practices' order" do
      practices =
        Regex.scan(
          ~r/\{#([a-z-]+)\}/,
          File.read!(Path.join(@root, "docs/agents/testing-practices.md")),
          capture: :all_but_first
        )
        |> List.flatten()

      surface = apply(@surface_module, :surface, [])
      covered = Enum.filter(practices, fn p -> Enum.any?(surface, &(&1.practice == p)) end)
      assert covered != []

      guides = %{
        "usage-rules.md" => File.read!(Path.join(@root, "packages/lagrange_gen/usage-rules.md"))
      }

      for {name, guide} <- guides do
        section =
          case Regex.run(~r/^## Tests\n(.*?)(?=^## |\z)/ms, guide || "", capture: :all_but_first) do
            [section] -> section
            nil -> flunk("#{name} has no \"## Tests\" section")
          end

        lines = String.split(section, "\n")

        at =
          for practice <- covered do
            index =
              Enum.find_index(lines, &String.contains?(&1, practice)) ||
                flunk("#{name} does not name #{practice}")

            line = Enum.at(lines, index)

            for row <- surface, row.practice == practice do
              assert String.contains?(line, entries(row.entry)),
                     "#{name}: #{practice} does not name #{Enum.join(entries(row.entry), " or ")}"
            end

            {practice, index}
          end

        order = at |> Enum.sort_by(&elem(&1, 1)) |> Enum.map(&elem(&1, 0))

        assert order == covered,
               "#{name} lists the practices in another order than testing-practices.md: #{inspect(order)}"
      end
    end
  end

  # A tag is named bare (`@tag :quarantine`) or with its value (`@tag tmp_dir: ...`, the
  # run-folder form that testing-practices.md P10 asks for instead of a bare `@tag :tmp_dir`).
  defp entries({:tag, tag}), do: ["@tag :#{tag}", "@tag #{tag}:"]
  defp entries({:use, module}), do: [module |> Module.split() |> List.last()]
  defp entries({_module, function, arity}), do: ["#{function}/#{arity}"]

  describe "an upgrade of an app generated before the kit" do
    @describetag scenario: "testing/FR-058/S5"

    @operation "test/tasks_web/operations/create_company_test.exs"
    @own "test/tasks_web/my_companies_test.exs"

    defp old_app do
      old = @fixture |> File.read!() |> Jason.decode!()

      edited =
        String.replace(
          old[@operation],
          ~r/\nend\n\z/,
          "\n\n  test \"my own check\", %{findings: findings} do\n    assert is_list(findings)\n  end\nend\n"
        )

      own = """
      defmodule TasksWeb.MyCompaniesTest do
        use ExUnit.Case, async: true

        test "samples are loaded" do
          assert Code.ensure_loaded?(TasksWeb.Samples)
        end
      end
      """

      Map.merge(old, %{@operation => edited, @own => own})
    end

    defp upgrade(files) do
      before =
        files
        |> then(&Igniter.Test.test_project(files: &1))
        |> Igniter.Test.apply_igniter!()

      after_upgrade =
        before
        |> Igniter.compose_task("lagrange_gen.upgrade", ["1.0.0", "1.1.0", "--yes"])
        |> Igniter.Test.apply_igniter!()

      {sources(before), sources(after_upgrade)}
    end

    test "changes under test/ only the helper and new test/support/*.ex, and samples.exs still loads" do
      {before, upgraded} = upgrade(old_app())

      changed =
        for {path, source} <- upgraded,
            String.starts_with?(path, "test/"),
            before[path] != source,
            not (path == "test/test_helper.exs" or
                   (before[path] == nil and path =~ ~r{\Atest/support/[^/]+\.ex\z})),
            do: path

      removed =
        for {path, _} <- before,
            String.starts_with?(path, "test/"),
            upgraded[path] == nil,
            do: path

      assert changed ++ removed == [],
             "the upgrade changed tests the app owns: #{inspect(changed ++ removed)}"

      assert upgraded["test/support/samples.exs"] == before["test/support/samples.exs"]

      assert upgraded["test/test_helper.exs"] =~ "Code.require_file",
             "samples.exs no longer loads"

      assert upgraded["test/test_helper.exs"] =~ "LagrangeTestKit.start(",
             "the kit is not started"

      assert upgraded["mix.exs"] =~
               ~s({:lagrange_test_kit, path: "vendor/lagrange_test_kit", only: :test})

      assert upgraded["config/test.exs"] =~ "config :lagrange_app, test_kit: true"
      assert Map.has_key?(upgraded, "test/support/data_case.ex")
      assert Map.has_key?(upgraded, "test/support/conn_case.ex")
    end
  end
end

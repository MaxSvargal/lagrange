defmodule Lagrange.Examples.UncheckedTest do
  @moduledoc """
  `report-what-the-kit-could-not-check`: a domain suite's `Unchecked` module fails on an action
  the kit cannot build and on a declared outcome no example covers, unless a skip names it with
  a reason.
  """
  # protects: report-what-the-kit-could-not-check
  # Sync: compiles_modules -- compiles fixture modules into the node's one code server
  use ExUnit.Case, async: false

  alias Lagrange.Examples.{Formatter, Info}

  @fx "Lagrange.Examples.UncheckedTest.Fx"

  defp resource(name, outcomes) do
    """
    defmodule #{@fx}.#{name} do
      use Ash.Resource,
        domain: #{@fx}.Domain,
        data_layer: Ash.DataLayer.Ets,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Lagrange.Resource, Lagrange.Resource.Verification]

      ets do
        private?(true)
      end

      tenant_isolation do
        isolated?(true)
      end

      attributes do
        uuid_primary_key(:id)
        attribute(:tenant_id, :uuid, allow_nil?: false, public?: true)
        attribute(:title, :string, allow_nil?: false, public?: true)
      end

      actions do
        defaults([:read])

        create :write do
          accept([:tenant_id, :title])
        end

        create :file do
          accept([:tenant_id, :title])
        end

        create :seal do
          accept([:tenant_id, :title])
          argument(:token, #{@fx}.Opaque, allow_nil?: false)
        end
      end

      policies do
        policy action_type(:create) do
          authorize_if(Lagrange.Resource.Test.ExamplesProduct.ClerkOfRow)
        end

        policy action_type(:read) do
          authorize_if(expr(tenant_id == ^actor(:company_id)))
        end
      end

      verification do
        outcomes(:file, #{outcomes})
      end
    end
    """
  end

  defp suite(name, resource, skip) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples.Domain,
        domain: #{@fx}.Domain,
        resources: [#{@fx}.#{resource}],
        product: Lagrange.Resource.Test.ExamplesProduct,
        skip: #{skip},
        register: false
    end
    """
  end

  setup_all do
    unless Code.ensure_loaded?(Module.concat([@fx, "BareSuite"])) do
      Code.compile_string("""
      defmodule #{@fx}.Domain do
        use Ash.Domain, validate_config_inclusion?: false

        resources do
          allow_unregistered?(true)
        end
      end

      defmodule #{@fx}.Opaque do
        use Ash.Type

        def storage_type(_constraints), do: :string
        def cast_input(value, _constraints), do: {:ok, value}
        def cast_stored(value, _constraints), do: {:ok, value}
        def dump_to_native(value, _constraints), do: {:ok, value}
      end

      #{resource("Note", "[:ok]")}
      #{resource("Memo", "[:ok]")}

      defmodule #{@fx}.MemoFile do
        use Lagrange.Examples, for: {#{@fx}.Memo, :file}, register: false

        example :files do
          input tenant_id: {:given, :tenant, :id}, title: "filed by hand"
        end
      end

      #{suite("BareSuite", "Note", "[]")}
      #{suite("SkippedSuite", "Note", ~s|[{{#{@fx}.Note, :seal}, "the token is a signed blob no generator draws"}, {{#{@fx}.Note, :file, {:outcome, :ok}}, "filed by the importer's own suite"}]|)}
      #{suite("CoveredSuite", "Memo", ~s|[{{#{@fx}.Memo, :seal}, "the token is a signed blob no generator draws"}]|)}

      #{resource("Draft", "[:ok]")}
      #{suite("DraftSuite", "Draft", ~s|[{{#{@fx}.Draft, :seal}, "the token is a signed blob no generator draws"}]|)}
      """)
    end

    :ok
  end

  defp fx(name), do: Module.concat([@fx, name])

  defp run_unchecked(suite) do
    module = Module.concat(fx(suite), "Unchecked")

    for test <- module.__ex_unit__().tests, into: %{} do
      result =
        try do
          apply(module, test.name, [%{module: module, test: test.name}])
          :passed
        rescue
          error in ExUnit.AssertionError -> {:failed, error.message}
        end

      {test.tags.subject |> String.split("/") |> List.last(), result}
    end
  end

  @tag subject: "Lagrange.Examples.Domain.assert_built!/1/an-unbuilt-action-fails"
  test "an action the kit cannot build fails the suite until a skip names it" do
    seal = Info.key({fx("Note"), :seal})

    assert %{"built" => {:failed, message}} = run_unchecked("BareSuite")
    assert message =~ "#{seal}: argument :token"
    assert message =~ "skip `{resource, action}` with a reason"

    assert %{"built" => :passed} = run_unchecked("SkippedSuite")

    assert {seal, "the token is a signed blob no generator draws"} in fx("SkippedSuite").__lagrange_skipped__()
  end

  @tag subject: "Lagrange.Examples.Domain.assert_covered!/2/an-uncovered-outcome-fails"
  test "an action with declared outcomes and no companion fails the suite, naming the outcome" do
    file = Info.key({fx("Note"), :file})

    refute Enum.any?(fx("BareSuite").__lagrange_keys__(), &String.starts_with?(&1, file <> "/"))
    assert %{"outcomes" => {:failed, message}} = run_unchecked("BareSuite")
    assert message =~ "  #{file} :ok"

    assert %{"outcomes" => :passed} = run_unchecked("SkippedSuite")

    assert {"#{file} outcome :ok", "filed by the importer's own suite"} in fx("SkippedSuite").__lagrange_skipped__()

    assert %{"outcomes" => :passed, "built" => :passed} = run_unchecked("CoveredSuite")
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Lagrange.Examples.Coverage.require_companions/2/an-unselected-companion-counts"
  test "a companion file the run did not load covers its outcome once required", %{tmp_dir: dir} do
    on_exit(fn ->
      Code.unrequire_files(Path.wildcard(Path.join(dir, "*_examples_test.exs")))

      for name <- ["DraftFile", "FirstFile", "NoteFile"] do
        module = fx(name)
        :code.purge(module)
        :code.delete(module)
        :code.purge(module)
      end
    end)

    draft = Path.join(dir, "draft_file_examples_test.exs")
    other = Path.join(dir, "note_file_examples_test.exs")

    File.write!(draft, """
    #{companion("FirstFile", "#{@fx}.Note")}
    alias #{@fx}.Draft, as: Entry
    #{companion("DraftFile", "Entry")}
    """)

    File.write!(other, companion("NoteFile", "#{@fx}.Note"))
    assert %{"outcomes" => {:failed, message}} = run_unchecked("DraftSuite")
    key = Info.key({fx("Draft"), :file})
    assert message =~ "  #{key} :ok"

    assert [^draft] = Lagrange.Examples.Coverage.require_companions([{key, :ok}], [dir])
    refute Code.ensure_loaded?(fx("NoteFile"))
    assert fx("FirstFile").options() == [register: false]
    assert fx("DraftFile").options() == [register: false]
    assert Lagrange.Examples.Coverage.case_options([]) == []
    assert %{"outcomes" => :passed} = run_unchecked("DraftSuite")
    assert Lagrange.Examples.Coverage.require_companions([{key, :ok}], [dir]) == []
  end

  defp companion(name, resource) do
    """
    defmodule #{@fx}.#{name} do
      use Lagrange.Examples, for: {#{resource}, :file}
      @options Lagrange.Examples.Coverage.case_options([])
      def options, do: @options

      example :files do
        input tenant_id: {:given, :tenant, :id}, title: "filed by hand"
      end
    end
    """
  end

  @tag subject: "Lagrange.Examples.Domain.plan/3/an-undeclared-outcome-skip-raises"
  test "a skip naming an outcome the action does not declare raises at load" do
    error =
      assert_raise ArgumentError, fn ->
        Code.compile_string(
          suite(
            "StaleSuite",
            "Memo",
            ~s|[{{#{@fx}.Memo, :file, {:outcome, :forbidden}}, "stale"}]|
          )
        )
      end

    assert error.message =~ "names no declared outcome"
    assert error.message =~ "[:ok]"
  end

  @tag subject: "Lagrange.Examples.Domain/unchecked-and-lock-are-derived"
  test "the Unchecked and Lock tests carry the derived tag, so `--only derived` runs them" do
    unless Code.ensure_loaded?(fx("LockedSuite")) do
      Code.compile_string("""
      defmodule #{@fx}.LockedSuite do
        use Lagrange.Examples.Domain,
          domain: #{@fx}.Domain,
          resources: [#{@fx}.Memo],
          product: Lagrange.Resource.Test.ExamplesProduct,
          skip: [{{#{@fx}.Memo, :seal}, "the token is a signed blob no generator draws"}],
          lock: "test/no_such.lock",
          register: false
      end
      """)
    end

    for {suite, name} <- [{"LockedSuite", "Unchecked"}, {"LockedSuite", "Lock"}] do
      module = Module.concat(fx(suite), name)
      tests = module.__ex_unit__().tests
      assert tests != []

      for test <- tests do
        assert test.tags[:derived] == inspect(fx("Domain")),
               "#{inspect(module)} #{test.name} has no derived tag: #{inspect(test.tags[:derived])}"
      end
    end
  end

  @tag subject: "Lagrange.Examples.Formatter.report/1/names-each-row"
  test "the run's report prints per domain what the suite could not check" do
    report =
      Formatter.report([
        Formatter.unchecked(fx("BareSuite"), Lagrange.Examples.Coverage.companions())
      ])

    assert report =~ "What the derived suites could not check: 1 domains"
    assert report =~ "#{inspect(fx("Domain"))}: not built 1, skipped 0, outcomes uncovered 1"
    assert report =~ "    not built #{Info.key({fx("Note"), :seal})}: argument :token"
    assert report =~ "    outcome uncovered #{Info.key({fx("Note"), :file})} :ok"
  end
end

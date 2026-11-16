defmodule Mix.Tasks.Lagrange.Engine.LintsTest do
  @moduledoc """
  `verification/FR-1075`, `verification/FR-019`: the examples lints read the
  apps of the project they run in, take a ceiling only from a flag, and name
  their fix.
  """
  # protects: verification/FR-1075, verification/FR-019
  # Sync: node_cwd -- each case runs a task inside a fixture umbrella, which changes the working directory.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Lagrange.Engine.Lint

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @ledger """
  defmodule Shop.Ledger do
    use Ash.Resource, extensions: [Lagrange.Resource.Verification]

    actions do
      update :withdraw do
        argument(:amount, :integer)
      end
    end

    verification do
      ensures(:withdraw, {Shop.LedgerChecks, :withdrew?})
    end
  end
  """

  @companion """
  defmodule Shop.LedgerChecks do
    def withdrew?(record, changeset) do
      again =
        changeset.data
        |> Ash.Changeset.for_update(:withdraw, %{amount: changeset.arguments.amount})
        |> Ash.update!()

      record.balance == again.balance
    end
  end
  """

  @properties """
  defmodule Shop.LedgerPropertyTest do
    use ExUnitProperties

    property "bare" do
      check all(n <- integer(), max_runs: 500, do: assert(is_integer(n)))
    end

    property "reasoned" do
      # Each draw opens a port.
      check all(n <- integer(), max_runs: 5, do: assert(is_integer(n)))
    end
  end
  """

  @tag scenario: "verification/FR-1075/S3"
  @tag subject: "verification/FR-1075/S3/the-tautology-lint-finds-the-product"
  test "the tautology lint finds a check in the companion of an umbrella app", %{tmp_dir: dir} do
    umbrella(dir, %{
      "apps/shop/lib/shop/ledger.ex" => @ledger,
      "apps/shop/test/shop/ledger_examples_test.exs" => @companion
    })

    error =
      assert_raise Mix.Error, fn ->
        in_umbrella(dir, fn -> Lint.Tautology.run([]) end)
      end

    assert error.message =~ "apps/shop/test/shop/ledger_examples_test.exs:"
    assert error.message =~ "Shop.LedgerChecks.withdrew?"
    assert error.message =~ "Shop.Ledger.withdraw"
  end

  @tag scenario: "verification/FR-019/S1"
  @tag subject: "verification/FR-019/S1/a-new-bare-literal-is-counted"
  test "max_runs counts the literal with no comment and not the one under a reason", %{
    tmp_dir: dir
  } do
    umbrella(dir, %{"apps/shop/test/shop/ledger_property_test.exs" => @properties})

    output = capture_io(fn -> in_umbrella(dir, fn -> Lint.MaxRuns.run([]) end) end)
    assert output =~ "lint.max_runs: 1 bare max_runs: literals"

    File.write!(Path.join(dir, "max_runs.ceiling"), "0\n")

    error =
      assert_raise Mix.Error, fn ->
        in_umbrella(dir, fn -> Lint.MaxRuns.run(["--ceiling", "max_runs.ceiling"]) end)
      end

    assert error.message =~ "1 bare max_runs: literals exceed the ceiling 0 in max_runs.ceiling"
    assert error.message =~ "apps/shop/test/shop/ledger_property_test.exs:5"
    refute error.message =~ "ledger_property_test.exs:10"
  end

  @tag subject: "verification/FR-1075/lint-examples-names-companion-untested"
  test "lint.examples names the companion or the untested reason" do
    message = Lint.Examples.missing_message(["Shop.Ledger.withdraw"])

    assert message =~ "  Shop.Ledger.withdraw"
    assert message =~ ~r/Fix: .*`\*_examples_test\.exs`.*`untested :action, "reason"`/
  end

  @tag subject: "verification/FR-1075/lint-tautology-names-each-file"
  test "lint.tautology names each file:line and the fix" do
    finding = %{
      kind: :ensures,
      file: "apps/shop/lib/shop/ledger.ex",
      line: 12,
      check: "balance",
      subject: "withdraw",
      call: "Ledger.withdraw(account)"
    }

    message = Lint.Tautology.message([finding])

    assert message =~ "apps/shop/lib/shop/ledger.ex:12"
    assert message =~ "Fix: at each file:line above, compute the expected value without"
  end

  defp umbrella(dir, files) do
    name = "LintFixture#{System.unique_integer([:positive])}"

    files
    |> Map.put("mix.exs", """
    defmodule #{name}.MixProject do
      use Mix.Project
      def project, do: [apps_path: "apps", deps: []]
    end
    """)
    |> Map.put("apps/shop/mix.exs", """
    defmodule #{name}.Shop.MixProject do
      use Mix.Project
      def project, do: [app: :shop, version: "0.1.0"]
    end
    """)
    |> Enum.each(fn {path, body} ->
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), body)
    end)
  end

  defp in_umbrella(dir, fun), do: Mix.Project.in_project(:lint_fixture, dir, fn _ -> fun.() end)
end

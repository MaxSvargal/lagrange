defmodule Gatehouse.ReviewTest.Quiet do
  @behaviour Gatehouse.Review.Source
  def name, do: :quiet
  def run(_diff, _opts), do: {:ok, []}
end

defmodule Gatehouse.ReviewTest.Missing do
  @behaviour Gatehouse.Review.Source
  def name, do: :missing
  def run(_diff, _opts), do: {:not_run, "no tool on this host"}
end

defmodule Gatehouse.ReviewTest.Loud do
  @behaviour Gatehouse.Review.Source
  def name, do: :loud

  def run(_diff, _opts) do
    {:ok,
     [
       Gatehouse.Review.Finding.new!(
         source: :blast,
         rule: "loud",
         file: "lib/a.ex",
         line: 2,
         claim: "says so.",
         failure: "it breaks."
       )
     ]}
  end
end

defmodule Gatehouse.ReviewTest do
  @moduledoc "`verification/FR-906`: a diff gets one report."
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Review
  alias Gatehouse.Review.Finding
  alias Gatehouse.ReviewTest.{Loud, Missing, Quiet}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp review(dir, sources, opts \\ []) do
    Review.run(
      dir,
      [base: "main", settings: [sources: sources, judge: nil, mutant_budget: 1000, yield: nil]] ++
        opts
    )
  end

  setup %{tmp_dir: dir} do
    repo!(dir, %{"lib/a.ex" => "defmodule A do\n  def a, do: 1\nend\n"})
    put!(dir, "lib/a.ex", "defmodule A do\n  def a, do: 2\nend\n")
    %{dir: dir}
  end

  test "the affected source names the test that calls the changed module, and no other", %{
    tmp_dir: tmp
  } do
    dir = Path.join(tmp, "project")
    File.mkdir_p!(dir)

    test_calling = fn module, call ->
      "defmodule #{module} do\n  use ExUnit.Case\n  test \"it\", do: #{call}\nend\n"
    end

    repo!(dir, %{
      ".gatehouse.exs" =>
        ~s([tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], globals: []]]),
      "lib/a.ex" => "defmodule A do\n  def a, do: 1\nend\n",
      "test/a_test.exs" => test_calling.("ATest", "A.a()"),
      "test/b_test.exs" => test_calling.("BTest", ":ok")
    })

    put!(dir, "lib/a.ex", "defmodule A do\n  def a, do: 2\nend\n")

    diff = %Gatehouse.Review.Diff{root: dir, base: "main"}
    assert {:ok, [finding]} = Gatehouse.Review.Affected.run(diff, [])
    assert %{source: :affected, file: "test/a_test.exs"} = finding
    assert finding.claim =~ "lib/a.ex"
  end

  @tag scenario: "verification/FR-906/S2"
  test "nothing found while a source could not run names it and does not call the diff clean",
       %{dir: dir} do
    report = review(dir, [Quiet, Missing])

    assert report.findings == []
    assert Review.not_run(report) == [{:missing, "no tool on this host"}]

    text = Review.markdown(report)
    assert text =~ "Not run: missing, no tool on this host."
    assert text =~ "Not a clean diff: missing did not run."
    refute text =~ "No findings from any source"

    json = JSON.decode!(Review.json(report))

    assert %{"name" => "missing", "status" => "not_run", "reason" => "no tool on this host"} in json[
             "sources"
           ]
  end

  @tag scenario: "verification/FR-906/S1"
  test "a changed arity of a published function names it and each calling file",
       %{tmp_dir: tmp} do
    dir = Path.join(tmp, "blast")
    File.mkdir_p!(dir)

    repo!(dir, %{
      "packages/core/api.snapshot" => "module Core.Api\nfun Core.Api.go/1\nfun Core.Api.stay/0\n",
      "packages/core/lib/core/api.ex" => """
      defmodule Core.Api do
        def go(x), do: x
        def stay, do: :ok
      end
      """,
      "packages/app/lib/app/user.ex" => """
      defmodule App.User do
        alias Core.Api
        def run, do: Api.go(1)
      end
      """,
      "packages/other/lib/other/piped.ex" => """
      defmodule Other.Piped do
        def run(x) do
          x
          |> Core.Api.go()
        end

        def stay, do: Core.Api.stay()
      end
      """,
      "packages/other/lib/other/unrelated.ex" => """
      defmodule Other.Unrelated do
        def go(x), do: Other.Piped.run(x)
      end
      """
    })

    put!(dir, "packages/core/lib/core/api.ex", """
    defmodule Core.Api do
      def go(x, y), do: {x, y}
      def stay, do: :ok
    end
    """)

    report = review(dir, [Gatehouse.Review.Blast])

    assert [{:blast, :ran}] = report.sources

    assert [
             {"packages/app/lib/app/user.ex", 3, "blast.removed"},
             {"packages/other/lib/other/piped.ex", 4, "blast.removed"}
           ] = Enum.map(report.findings, &{&1.file, &1.line, &1.rule})

    assert Enum.all?(report.findings, &(&1.claim =~ "Core.Api.go/1"))
  end

  test "a touched body of a published function names its callers at the definition",
       %{tmp_dir: tmp} do
    dir = Path.join(tmp, "body")
    File.mkdir_p!(dir)

    repo!(dir, %{
      "api.snapshot" => "fun Core.go/1\n",
      "lib/core.ex" => "defmodule Core do\n  def go(x), do: x\nend\n",
      "lib/user.ex" => "defmodule User do\n  def run, do: &Core.go/1\nend\n"
    })

    put!(dir, "lib/core.ex", "defmodule Core do\n  def go(x), do: x + 1\nend\n")

    assert [%Finding{rule: "blast.changed", file: "lib/core.ex", line: 2, claim: claim}] =
             review(dir, [Gatehouse.Review.Blast]).findings

    assert claim =~ "Core.go/1, called from 1 file(s): lib/user.ex."
  end

  test "a source left out by --source is listed as not run", %{dir: dir} do
    report = review(dir, [Quiet], only: [:other])
    assert Review.not_run(report) == [{:quiet, "not selected by --source"}]
  end

  test "each finding names its file, line, claim and failure", %{dir: dir} do
    report = review(dir, [Loud])
    assert [%Finding{file: "lib/a.ex", line: 2}] = report.findings
    assert Review.markdown(report) =~ "- `lib/a.ex:2` blast/loud: says so. Fails: it breaks."
  end

  test "a finding without a failure is refused" do
    assert_raise ArgumentError, fn ->
      Finding.new!(source: :blast, rule: "r", file: "f", line: 1, claim: "c", failure: " ")
    end
  end
end

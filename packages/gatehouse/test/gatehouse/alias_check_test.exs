defmodule Gatehouse.AliasCheckTest do
  @moduledoc "A gate defined as a mix alias records its pass, or the check names the missing step (`testing/FR-1286`)."
  # protects: Gatehouse.AliasCheck, mix gatehouse.alias.check and the refusal of mix gatehouse.passed
  # Sync: compiles_modules -- each fixture mix.exs defines its project module and Mix.Project.in_project changes the cwd
  use ExUnit.Case, async: false

  import Gatehouse.GitFixture

  alias Gatehouse.AliasCheck
  alias Mix.Tasks.Gatehouse.Alias.Check

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A product's mix.exs loads `Gatehouse.GateSlot` from this script.
  @gate_slot Path.expand("../../priv/mix/gate_slot.exs", __DIR__)

  # A product at `dir` whose mix.exs starts with `prelude` and has `aliases`
  # (Elixir source). Each has its own app name: `Mix.Project.in_project/3`
  # caches a project by its app.
  defp product!(dir, aliases, prelude \\ "") do
    n = System.unique_integer([:positive])

    put!(dir, "mix.exs", """
    #{prelude}
    defmodule AliasCheckFixture#{n}.MixProject do
      use Mix.Project
      def project, do: [app: :shop#{n}, version: "0.1.0", aliases: #{aliases}]
    end
    """)

    put!(dir, ".gatehouse.exs", "[]\n")
    String.to_atom("shop#{n}")
  end

  defp in_product(app, dir, fun), do: Mix.Project.in_project(app, dir, fn _module -> fun.() end)

  # The task's exit reason, or `nil` when it returns.
  defp check(app, dir), do: in_product(app, dir, fn -> exit_of(fn -> Check.run([]) end) end)

  defp exit_of(fun) do
    _ = fun.()
    nil
  catch
    :exit, reason -> reason
  end

  @tag scenario: "testing/FR-1286/S1"
  test "a prepush alias without the record step exits 1 naming the gate and the step", %{
    tmp_dir: dir
  } do
    app = product!(dir, ~s([prepush: ["test", "format --check-formatted"]]))

    assert check(app, dir) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [text]}
    assert text =~ "shop"
    assert text =~ "`prepush` alias"
    assert text =~ ~s("gatehouse.passed.record prepush")
  end

  @tag scenario: "testing/FR-1286/S2"
  test "the same alias ending with the record passes", %{tmp_dir: dir} do
    app =
      product!(
        dir,
        ~s([prepush: ["test", "format --check-formatted", "gatehouse.passed.record prepush"]])
      )

    refute check(app, dir)
    assert_received {:mix_shell, :info, ["alias_check: " <> _]}
  end

  @tag scenario: "testing/FR-1286/S3"
  test "a record followed by another step fails", %{tmp_dir: dir} do
    app =
      product!(
        dir,
        ~s([prepush: ["test", "gatehouse.passed.record prepush", "format --check-formatted"]])
      )

    assert check(app, dir) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [text]}
    assert text =~ "has a step after `gatehouse.passed.record prepush`"
  end

  @tag scenario: "testing/FR-1286/S4"
  test "the pre-push refusal of an alias gate names the alias and the record step", %{
    tmp_dir: dir
  } do
    repo!(dir, %{".gitignore" => "_build/\n"})
    app = product!(dir, ~s([prepush: ["test"]]))
    commit!(dir, "product")
    head = dir |> git!(["rev-parse", "HEAD"]) |> String.trim()

    exit =
      in_product(app, dir, fn -> catch_exit(Mix.Tasks.Gatehouse.Passed.run(["prepush", head])) end)

    assert exit == {:shutdown, 1}
    assert_received {:mix_shell, :error, [refused]}
    assert refused =~ head
    assert refused =~ "`prepush` alias of mix.exs"
    assert refused =~ "gatehouse.passed.record prepush"
  end

  @tag scenario: "testing/FR-1286/S5"
  test "a precommit alias, the gate the trunk pre-push reads, without the record step fails", %{
    tmp_dir: dir
  } do
    app = product!(dir, ~s([precommit: ["compile", "test"]]))

    assert check(app, dir) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [text]}
    assert text =~ "`precommit` alias"
    assert text =~ ~s("gatehouse.passed.record precommit")

    app = product!(dir, ~s([precommit: ["compile", "gatehouse.passed.record precommit"]]))
    refute check(app, dir)
  end

  test "a single task, a plain function and no alias" do
    assert AliasCheck.status([aliases: [prepush: "test"]], "prepush") ==
             {:missing, ~s(is the single task "test")}

    assert {:missing, "is a function" <> _} =
             AliasCheck.status([aliases: [prepush: fn _ -> :ok end]], "prepush")

    assert AliasCheck.status([aliases: []], "prepush") == :none
  end

  test "a gate Gatehouse runs itself is out of scope", %{tmp_dir: dir} do
    for aliases <- [
          [prepush: "gatehouse.run prepush"],
          [prepush: ["deps.get", "gatehouse.run prepush"]]
        ] do
      assert AliasCheck.status([aliases: aliases], "prepush") == :gatehouse
    end

    slot = "Code.require_file(#{inspect(@gate_slot)})"
    status = fn app -> in_product(app, dir, &prepush_status/0) end

    assert dir
           |> product!(~s|[prepush: Gatehouse.GateSlot.alias("gatehouse.run prepush")]|, slot)
           |> status.() == :gatehouse

    assert {:missing, _} =
             dir
             |> product!(~s|[prepush: Gatehouse.GateSlot.alias("gatehouse.lanes")]|, slot)
             |> status.()
  end

  defp prepush_status, do: AliasCheck.status(Mix.Project.config(), "prepush")

  test "the product precommit runs the check as a step" do
    assert :alias_check in Gatehouse.Preset.steps(:product, :precommit)
    assert Gatehouse.Steps.step(:alias_check).name == "alias_check"
  end
end

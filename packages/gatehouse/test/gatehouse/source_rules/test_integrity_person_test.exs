defmodule Gatehouse.SourceRules.TestIntegrityPersonTest do
  @moduledoc "A person's test rewrite is the baseline for its file (`verification/FR-1302`)."
  # guards: Gatehouse.SourceRules.TestIntegrity
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.SourceRules.TestIntegrity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @test_file "test/shop_test.exs"
  @other_file "test/cart_test.exs"

  @tests """
  defmodule ShopTest do
    use ExUnit.Case

    test "totals" do
      assert Shop.total([1, 2]) == 3
      assert Shop.total([]) == 0
      refute Shop.total([1]) == 0
      assert_raise ArgumentError, fn -> Shop.total(nil) end
    end
  end
  """

  @cart """
  defmodule CartTest do
    use ExUnit.Case

    test "count" do
      assert Cart.count([1, 2]) == 2
      assert Cart.count([]) == 0
      refute Cart.count([1]) == 0
    end
  end
  """

  @person [
    "Approved-By: person",
    "Approval-Rule: by-name",
    "Person: Ana <ana@example.com>"
  ]

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => ~s([persons: ["ana@example.com"]]\n),
      "lib/shop.ex" => "defmodule Shop do\n  def total(xs), do: Enum.sum(xs)\nend\n",
      @test_file => @tests,
      @other_file => @cart
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    :ok
  end

  # Three assertion lines out, one in.
  defp weakened do
    @tests
    |> String.replace("    assert Shop.total([]) == 0\n", "")
    |> String.replace("    refute Shop.total([1]) == 0\n", "")
    |> String.replace(
      "    assert_raise ArgumentError, fn -> Shop.total(nil) end\n",
      "    assert is_integer(Shop.total([2]))\n"
    )
  end

  defp commit_as(dir, subject, trailers) do
    git!(dir, ["add", "-A"])

    message = Enum.join([subject, "" | trailers], "\n")

    git!(dir, [
      "-c",
      "user.name=Ana",
      "-c",
      "user.email=ana@example.com",
      "commit",
      "-q",
      "--allow-empty",
      "-m",
      message
    ])
  end

  defp person_rewrite(dir, trailers \\ @person) do
    put!(dir, @test_file, weakened())
    commit_as(dir, "Rewrite the shop test", trailers)
  end

  defp touch_lib(dir),
    do:
      put!(dir, "lib/shop.ex", "defmodule Shop do\n  def total(xs), do: Enum.sum(xs) + 0\nend\n")

  # The node's `Mix.Shell.Process` sends each line the run prints to this test.
  defp run(dir) do
    result = TestIntegrity.run(dir, actor: :agent)
    {shell_output(), result}
  end

  defp shell_output(acc \\ []) do
    receive do
      {:mix_shell, _kind, [text]} -> shell_output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  @tag scenario: "verification/FR-1302/S1"
  test "a person's rewrite does not block a later agent commit and is named", %{tmp_dir: dir} do
    person_rewrite(dir)
    touch_lib(dir)
    commit_as(dir, "Touch the lib", [])
    put!(dir, "docs/notes.md", "notes\n")

    {out, result} = run(dir)

    assert result == :ok
    assert out =~ "#{@test_file}: measured from person commit"
    assert out =~ "Ana <ana@example.com>"
  end

  @tag scenario: "verification/FR-1302/S2"
  test "an agent edit after the person commit is measured from it", %{tmp_dir: dir} do
    person_rewrite(dir)

    put!(
      dir,
      @test_file,
      weakened()
      |> String.replace("    assert Shop.total([1, 2]) == 3\n", "")
      |> String.replace(
        "    assert is_integer(Shop.total([2]))\n",
        "    assert Shop.total([2]) == 2\n"
      )
    )

    touch_lib(dir)

    {_out, result} = run(dir)

    assert {:error, text} = result
    assert text =~ "#{@test_file}: 2 assertion lines removed and 1 added against person commit"
  end

  @tag scenario: "verification/FR-1302/S2"
  test "an agent rewrite with no lib change after the person commit still blocks", %{
    tmp_dir: dir
  } do
    person_rewrite(dir)
    put!(dir, @test_file, String.replace(weakened(), "([2])", "([3])"))

    {_out, result} = run(dir)

    assert {:error, text} = result
    assert text =~ "an existing test changed while no file under lib/ or priv/ did"
  end

  @tag scenario: "verification/FR-1302/S3"
  for {name, trailers} <- [
        orchestrator: [
          "Approved-By: orchestrator",
          "Approval-Rule: outside-the-escalation-list",
          "Person: Ana <ana@example.com>"
        ],
        no_rule: ["Approved-By: person", "Person: Ana <ana@example.com>"],
        empty_person: ["Approved-By: person", "Approval-Rule: by-name", "Person:"]
      ] do
    test "incomplete trailers (#{name}) leave the base as the baseline", %{tmp_dir: dir} do
      person_rewrite(dir, unquote(trailers))
      touch_lib(dir)
      commit_as(dir, "Touch the lib", [])
      put!(dir, "docs/notes.md", "notes\n")

      {out, result} = run(dir)

      assert {:error, text} = result
      assert text =~ "3 assertion lines removed and 1 added against the base"
      refute out =~ "measured from person commit"
    end
  end

  @tag scenario: "verification/FR-1302/S4"
  test "files are measured one by one", %{tmp_dir: dir} do
    person_rewrite(dir)
    put!(dir, @other_file, String.replace(@cart, "    assert Cart.count([]) == 0\n", ""))
    touch_lib(dir)

    {_out, result} = run(dir)

    assert {:error, text} = result
    assert text =~ @other_file
    refute text =~ @test_file
  end

  @tag scenario: "verification/FR-1302/S5"
  test "an agent commit after the person commit keeps the person baseline", %{tmp_dir: dir} do
    person_rewrite(dir)
    put!(dir, @test_file, String.replace(weakened(), "== 3", "== 3.0"))
    touch_lib(dir)
    commit_as(dir, "Agent edit", [])
    put!(dir, "docs/notes.md", "notes\n")

    {out, result} = run(dir)

    assert result == :ok
    assert out =~ "measured from person commit"
  end
end

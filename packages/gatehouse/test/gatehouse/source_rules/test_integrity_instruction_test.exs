defmodule Gatehouse.SourceRules.TestIntegrityInstructionTest do
  @moduledoc "A person's recorded instruction lets the orchestrator commit the tests it covers."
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

    @tag scenario: "shop/S1"
    test "totals" do
      assert Shop.total([1, 2]) == 3
    end
  end
  """

  @cart """
  defmodule CartTest do
    use ExUnit.Case

    test "count" do
      assert Cart.count([1, 2]) == 2
    end
  end
  """

  @instruction [
    "Approved-By: person",
    "Approval-Rule: instruction",
    "Person: Ana <ana@example.com>",
    "Instruction: rekey the shop test",
    "Covers: test/shop_test.exs"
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

  defp instruct(dir, trailers) do
    message = Enum.join(["Record the person's instruction", "" | trailers], "\n")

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

  defp rekey(dir),
    do: put!(dir, @test_file, String.replace(@tests, ~s("shop/S1"), ~s("Shop/totals")))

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

  test "a test-only edit the instruction covers is reported, not blocking", %{tmp_dir: dir} do
    instruct(dir, @instruction)
    rekey(dir)

    {out, result} = run(dir)

    assert result == :ok
    assert out =~ "#{@test_file}: under instruction"
    assert out =~ "rekey the shop test"
  end

  test "a test file the instruction does not cover still blocks", %{tmp_dir: dir} do
    instruct(dir, @instruction)
    put!(dir, @other_file, String.replace(@cart, "== 2", "== 2.0"))

    {_out, result} = run(dir)

    assert {:error, text} = result
    assert text =~ @other_file
  end

  for {name, drop} <- [
        no_words: "Instruction:",
        no_covers: "Covers:",
        other_rule: "Approval-Rule:"
      ] do
    test "an instruction without its #{name} trailer blocks", %{tmp_dir: dir} do
      trailers = Enum.reject(@instruction, &String.starts_with?(&1, unquote(drop)))

      trailers =
        if unquote(name) == :other_rule, do: ["Approval-Rule: by-name" | trailers], else: trailers

      instruct(dir, trailers)
      rekey(dir)

      {_out, result} = run(dir)

      assert {:error, text} = result
      assert text =~ @test_file
    end
  end
end

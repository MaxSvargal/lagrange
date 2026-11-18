defmodule Gatehouse.CeilingRaiseTest do
  @moduledoc "A person raises a ceiling through a path the gates recognize (`verification/FR-1277`)."
  # protects: Gatehouse.Ceilings, mix gatehouse.ceiling.raise and the readonly exemption of a person's raise
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.{Ceilings, Readonly}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @ceiling "docs/agents/ceilings/quarantine.ceiling"
  @person "P <p@example.com>"
  @agent ["-c", "user.name=agent", "-c", "user.email=agent@bot"]

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gitignore" => "_build/\n",
      ".gatehouse.exs" =>
        ~s([persons: ["p@example.com"], readonly: ["docs/agents/ceilings/**"]]\n),
      @ceiling => "10\n",
      "lib/a.ex" => "a\n"
    })

    git!(dir, ["config", "user.name", "P"])
    git!(dir, ["config", "user.email", "p@example.com"])
    %{base: dir |> git!(["rev-parse", "HEAD"]) |> String.trim()}
  end

  defp head(dir), do: dir |> git!(["rev-parse", "HEAD"]) |> String.trim()

  defp raise!(dir, value, actor \\ :person),
    do: Ceilings.raise_ceiling(dir, "quarantine", value, actor: actor, reason: "the suite grew")

  # A commit of everything under `dir` by `author` (git `-c` flags) with `message`.
  defp commit_as!(dir, author, message) do
    git!(dir, ["add", "-A"])
    git!(dir, author ++ ["commit", "-q", "-m", message])
  end

  @tag scenario: "verification/FR-1277/S1"
  test "a person's raise on main is no finding in a detached checkout", %{
    tmp_dir: dir,
    base: base
  } do
    assert {:ok, sha} = raise!(dir, 12)
    git!(dir, ["checkout", "-q", "--detach", sha])

    assert File.read!(Path.join(dir, @ceiling)) == "12\n"
    assert git!(dir, ["show", "--name-only", "--format=", sha]) == @ceiling <> "\n"

    message = git!(dir, ["log", "-1", "--format=%B", sha])
    assert message =~ "Approved-By: person"
    assert message =~ "Person: #{@person}"
    assert message =~ "Ceiling-Raise: quarantine 10 12"

    assert Ceilings.raises(dir, base: base) == []
    assert Readonly.run(dir, base: base, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-1277/S2"
  test "an agent or a runner is refused and nothing changes", %{tmp_dir: dir, base: base} do
    for actor <- [:agent, :runner] do
      assert {:error, text} = raise!(dir, 12, actor)
      assert text =~ inspect(actor)
    end

    assert File.read!(Path.join(dir, @ceiling)) == "10\n"
    assert head(dir) == base
    assert git!(dir, ["status", "--porcelain"]) == ""
  end

  @tag scenario: "verification/FR-1277/S3"
  test "an agent's hand edit with a copied trailer stays a violation", %{tmp_dir: dir, base: base} do
    put!(dir, @ceiling, "12\n")
    commit_as!(dir, @agent, "Raise\n\nCeiling-Raise: quarantine 10 12\n")

    assert [finding] = Ceilings.raises(dir, base: base)
    assert finding =~ "#{@ceiling}: rose from 10 to 12"
    assert {:error, _} = Readonly.run(dir, base: base, actor: :agent)
  end

  test "an agent's commit with a person's trailers copied stays a violation", %{
    tmp_dir: dir,
    base: base
  } do
    put!(dir, @ceiling, "12\n")

    commit_as!(
      dir,
      @agent,
      "Raise\n\nApproved-By: person\nPerson: #{@person}\nCeiling-Raise: quarantine 10 12\n"
    )

    assert [finding] = Ceilings.raises(dir, base: base)
    assert finding =~ "rose from 10 to 12"
  end

  @tag scenario: "verification/FR-1277/S4"
  test "a person's trailer for 12 does not cover 15 or another file", %{tmp_dir: dir, base: base} do
    put!(dir, @ceiling, "15\n")
    put!(dir, "lib/a.ex", "b\n")

    commit_as!(
      dir,
      [],
      "Raise\n\nApproved-By: person\nPerson: #{@person}\nCeiling-Raise: quarantine 10 12\n"
    )

    findings = Ceilings.raises(dir, base: base)
    assert Enum.any?(findings, &(&1 =~ "#{@ceiling}: rose from 10 to 15"))

    assert Enum.any?(
             findings,
             &(&1 =~ "carries `Ceiling-Raise: quarantine` and also changes lib/a.ex")
           )
  end

  test "a raise within the trailer's value in a commit that changes another file is reported", %{
    tmp_dir: dir,
    base: base
  } do
    put!(dir, @ceiling, "12\n")
    put!(dir, "lib/a.ex", "b\n")

    commit_as!(
      dir,
      [],
      "Raise\n\nApproved-By: person\nPerson: #{@person}\nCeiling-Raise: quarantine 10 12\n"
    )

    assert Enum.any?(Ceilings.raises(dir, base: base), &(&1 =~ "rose from 10 to 12"))
  end

  @tag scenario: "verification/FR-1277/S5"
  test "a falling ceiling by any author reports nothing", %{tmp_dir: dir, base: base} do
    put!(dir, @ceiling, "8\n")
    commit_as!(dir, @agent, "Lower")

    assert Ceilings.raises(dir, base: base) == []
  end

  test "a person the list does not hold, a missing file and a non-raise are refused", %{
    tmp_dir: dir,
    base: base
  } do
    assert {:error, text} =
             Ceilings.raise_ceiling(dir, "quarantine", 12,
               actor: :person,
               reason: "r",
               person: "Q <q@example.com>"
             )

    assert text =~ "persons:"
    assert {:error, text} = Ceilings.raise_ceiling(dir, "prose", 12, actor: :person, reason: "r")
    assert text =~ "does not exist"
    assert {:error, text} = raise!(dir, 10)
    assert text =~ "no raise"
    assert head(dir) == base
  end

  test "a person added to the list in the same range does not count", %{tmp_dir: dir, base: base} do
    put!(dir, ".gatehouse.exs", ~s([persons: ["p@example.com", "agent@bot"]]\n))
    commit_as!(dir, @agent, "List the agent")
    put!(dir, @ceiling, "12\n")

    commit_as!(
      dir,
      @agent,
      "Raise\n\nApproved-By: person\nPerson: agent <agent@bot>\nCeiling-Raise: quarantine 10 12\n"
    )

    assert [_finding] = Ceilings.raises(dir, base: base)
  end

  test "a person's raise followed by an uncommitted edit is not exempt from readonly", %{
    tmp_dir: dir,
    base: base
  } do
    git!(dir, ["checkout", "-q", "-b", "work"])
    assert {:ok, _sha} = raise!(dir, 12)
    put!(dir, @ceiling, "13\n")

    assert {:error, _} = Readonly.run(dir, base: base, actor: :agent)
    assert [_finding] = Ceilings.raises(dir, base: base)
  end

  test "the task needs a name, an integer value and a reason" do
    assert_raise Mix.Error, ~r/Usage/, fn ->
      Mix.Tasks.Gatehouse.Ceiling.Raise.run(["quarantine", "12"])
    end

    assert_raise Mix.Error, ~r/Usage/, fn ->
      Mix.Tasks.Gatehouse.Ceiling.Raise.run(["quarantine", "twelve", "--reason", "r"])
    end
  end

  test "the product precommit runs the ceiling check" do
    assert :ceilings in Gatehouse.Preset.steps(:product, :precommit)
    assert Gatehouse.Steps.step(:ceilings).name == "ceilings"
  end
end

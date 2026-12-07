defmodule Gatehouse.ReadonlyPersonTest do
  @moduledoc "A read-only path only persons changed passes whoever runs the step (`verification/FR-9121`)."
  # guards: Gatehouse.Readonly, Gatehouse.Ceilings
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Readonly

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @person "P <p@example.com>"
  @agent "agent <agent@bot>"
  @approved "Approved-By: person\nApproval-Rule: instruction\nPerson: P <p@example.com>\n" <>
              "Instruction: archive ok\nCovers: openspec/specs/**\n"

  setup %{tmp_dir: dir} do
    repo!(dir, %{
      ".gatehouse.exs" => ~s([persons: ["p@example.com"], readonly: ["openspec/specs/**"]]\n),
      "openspec/specs/a/spec.md" => "a\n",
      "openspec/specs/b/spec.md" => "b\n"
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    %{base: dir |> git!(["rev-parse", "HEAD"]) |> String.trim()}
  end

  defp commit_as!(dir, author, message) do
    git!(dir, ["add", "-A"])
    git!(dir, ~w(-c user.name=t -c user.email=t@t commit -q --author) ++ [author, "-m", message])
  end

  @tag scenario: "verification/FR-9121/S1"
  test "a range whose read-only changes are all person commits passes an agent's run", %{
    tmp_dir: dir,
    base: base
  } do
    put!(dir, "openspec/specs/a/spec.md", "a2\n")
    File.rm!(Path.join(dir, "openspec/specs/b/spec.md"))
    put!(dir, "openspec/specs/c/spec.md", "c\n")
    commit_as!(dir, @person, "Archive a change\n\n" <> @approved)

    assert Readonly.run(dir, base: base, actor: :agent) == :ok
  end

  @tag scenario: "verification/FR-9121/S2"
  test "an agent commit in the range blocks the path it touched", %{tmp_dir: dir, base: base} do
    put!(dir, "openspec/specs/a/spec.md", "a2\n")
    put!(dir, "openspec/specs/b/spec.md", "b2\n")
    commit_as!(dir, @person, "Archive a change\n\n" <> @approved)
    put!(dir, "openspec/specs/a/spec.md", "a3\n")
    commit_as!(dir, @agent, "Edit a spec")

    assert {:error, text} = Readonly.run(dir, base: base, actor: :agent)
    assert text =~ "openspec/specs/a/spec.md: modified against #{base}"
    refute text =~ "openspec/specs/b/spec.md"
  end

  test "an uncommitted edit over a person commit blocks", %{tmp_dir: dir, base: base} do
    put!(dir, "openspec/specs/a/spec.md", "a2\n")
    commit_as!(dir, @person, "Archive a change\n\n" <> @approved)
    put!(dir, "openspec/specs/a/spec.md", "a3\n")

    assert {:error, text} = Readonly.run(dir, base: base, actor: :agent)
    assert text =~ "openspec/specs/a/spec.md"
  end

  @tag scenario: "verification/FR-9121/S3"
  test "a person's author email without the person trailers blocks", %{tmp_dir: dir, base: base} do
    put!(dir, "openspec/specs/a/spec.md", "a2\n")
    commit_as!(dir, @person, "Edit a spec")

    assert {:error, text} = Readonly.run(dir, base: base, actor: :agent)
    assert text =~ "openspec/specs/a/spec.md"
  end

  @tag scenario: "verification/FR-9121/S3"
  test "copied trailers on an agent's commit block", %{tmp_dir: dir, base: base} do
    put!(dir, "openspec/specs/a/spec.md", "a2\n")
    commit_as!(dir, @agent, "Edit a spec\n\n" <> @approved)

    assert {:error, _} = Readonly.run(dir, base: base, actor: :agent)
  end

  @tag scenario: "verification/FR-9121/S3"
  test "an author the base's `persons:` does not list blocks, though it names itself", %{
    tmp_dir: dir,
    base: base
  } do
    put!(dir, ".gatehouse.exs", ~s([persons: ["p@example.com", "agent@bot"]]\n))
    put!(dir, "openspec/specs/a/spec.md", "a2\n")

    commit_as!(
      dir,
      @agent,
      "Edit a spec\n\nApproved-By: person\nPerson: agent <agent@bot>\n"
    )

    assert {:error, text} = Readonly.run(dir, base: base, actor: :agent)
    assert text =~ "openspec/specs/a/spec.md"
  end
end

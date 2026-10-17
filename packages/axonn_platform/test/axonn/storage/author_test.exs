defmodule Axonn.Storage.AuthorTest do
  @moduledoc """
  A person's commit and an agent's commit are told apart from `git log` alone,
  with no database lookup and no reading of the email.

  ## Why the trailer, and why a test rather than a convention

  The email is the wrong discriminator: it names a role, and the first rename
  makes a regex over it attribute an agent's commit to a person, silently, in
  the one surface whose subject is who did what. So one case renames a role's
  display name and asserts the answer does not move.

  ## Fault injection

  - mutant: `Author.message_with_trailers/2` returns `message` unchanged -> red on the three `Axonn-Origin` cases.
  - mutant: `Author.agent/2` builds its email from `Role.label/1` -> red on the rename case.
  """
  use ExUnit.Case, async: true

  alias Axonn.Engine.Role
  alias Axonn.Storage.Author
  alias Axonn.Storage.Repository

  @run_id "018f9c2a-run"

  setup do
    root =
      Path.join(Axonn.Storage.Filesystem.root(), "author-#{System.unique_integer([:positive])}")

    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf(root) end)
    {:ok, ^root} = Repository.ensure(root)
    %{root: root}
  end

  describe "a person and an agent, from `git log` alone (studio/FR-062/S4)" do
    test "🔒 the origin is a trailer field, not a guess about the email", %{root: root} do
      commit(
        root,
        "notes.md",
        "a person's own\n",
        Author.person("A Person", "person@example.com")
      )

      assert trailer(root, Author.origin_trailer()) == "person"
      assert trailer(root, Author.run_trailer()) == ""

      commit(root, "lib/app.ex", "# an agent's\n", Author.agent(:coder, @run_id))

      assert trailer(root, Author.origin_trailer()) == "agent"
      assert trailer(root, Author.run_trailer()) == @run_id
    end

    test "the platform's own commits say so too", %{root: root} do
      commit(root, "generated.ex", "# platform\n", Repository.platform_author())

      assert trailer(root, Author.origin_trailer()) == "platform"
    end

    test "a person still reads a name in the log, which is what the author line is for",
         %{root: root} do
      commit(
        root,
        "lib/app.ex",
        "# an agent's\n",
        Author.agent(:coder, @run_id, Role.label(:coder))
      )

      assert log(root, "%an") == Role.label(:coder)
      assert log(root, "%ae") =~ "@agents.axonn.local"
    end
  end

  describe "a role's display name is a display detail (design.md D8)" do
    # ⚠️ The rename is simulated: a test cannot rewrite `Role`'s `Ash.Type.Enum`
    # labels at runtime.
    #
    # The requirement is whether attribution derives from the label, so the
    # assertion is that neither the address nor the trailer contains it.
    test "🔒 attribution does not move when the label does", %{root: root} do
      author = Author.agent(:coder, @run_id)
      label = Role.label(:coder)

      refute author.email =~ String.downcase(label),
             """
             The agent's address is built from the role's label (#{inspect(label)}).
             Renaming the role would rewrite the address, and a history a year
             old would name an author that no longer exists.
             """

      assert author.email == "coder@agents.axonn.local"

      commit(root, "lib/app.ex", "# an agent's\n", author)

      assert trailer(root, Author.origin_trailer()) == "agent"
      refute trailer(root, Author.origin_trailer()) =~ label
    end
  end

  defp commit(root, path, contents, author) do
    File.mkdir_p!(Path.dirname(Path.join(root, path)))
    File.write!(Path.join(root, path), contents)
    {:ok, _sha} = Repository.commit(root, "Write #{path}", author)
  end

  defp trailer(root, key) do
    log(root, "%(trailers:key=#{key},valueonly)")
  end

  defp log(root, format) do
    {output, 0} =
      System.cmd("git", ["log", "-1", "--format=" <> format],
        cd: root,
        env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_SYSTEM", "/dev/null"}],
        stderr_to_stdout: true
      )

    String.trim(output)
  end
end

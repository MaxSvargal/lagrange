defmodule Axonn.Storage.PersonRangesTest do
  @moduledoc """
  Which lines of a file a person owns, read from the workspace's own history.

  ## What "the same fact from the same place" means here, and how it is driven apart

  The mark on an item and the ranges an agent run is told not to touch are one
  fact. Nothing in this file ever TELLS `person_ranges/2` anything: every test
  makes an edit the way the product makes it -- `Axonn.Studio.edit_element/5`
  for a person, `Session.checkpoint/2` with an agent author for an agent -- and
  then asks the repository. An implementation that kept a second store would
  have to be fed, and there is nothing here that feeds it, so it answers `[]`
  and every test below reddens.

  The seeding is deliberately hostile to the plausible shortcuts:

    * an agent commit lands AFTER the person's, so an implementation reading
      only the newest commit reports nothing;
    * an agent commit touches a line the person never did, so an implementation
      returning "lines that changed since the checkpoint" reports too much;
    * the person's commits are made by the real path, which sets an author
      address *and* the `Axonn-Origin` trailer, so an implementation reading the
      address alone cannot be told from one reading the trailer -- and the
      trailerless commit in the last test is what tells them apart.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Storage.Author
  alias Axonn.Storage.Filesystem
  alias Axonn.Storage.Repository
  alias Axonn.Storage.Workspace.Session
  alias Axonn.Studio
  alias Axonn.TestSupport.Generators
  alias Axonn.TestSupport.RoutingFixture

  @page "lib/app_web/controllers/page_html/home.html.heex"

  @source """
  <section class="hero">
    <h1 data-phx-loc="2" class="title">Welcome aboard</h1>
    <p data-phx-loc="3">Everything is running.</p>
    <h2 data-phx-loc="4" class="next">Next steps</h2>
    <p data-phx-loc="5">Read the guide.</p>
  </section>
  """

  setup do
    owner = Generators.Tenancy.active_tenant()
    %{project: project, environment: environment} = RoutingFixture.environment_for(owner.id)

    {:ok, root} =
      Filesystem.workspace_path(%{tenant_ref: owner.id, environment_ref: environment.id})

    File.mkdir_p!(Path.dirname(Path.join(root, @page)))
    File.write!(Path.join(root, @page), @source)
    on_exit(fn -> File.rm_rf(root) end)

    {:ok, ^root} = Session.ensure(root)
    _ = Session.checkpoint(root, Author.agent(:coder, "run-seed"))

    {:ok, scope} =
      Axonn.Scope.for_tenant(owner,
        actor: Generators.Accounts.normal_actor(%{email: "owner@example.com"})
      )

    %{project: project, root: root, scope: scope}
  end

  # The product's own write path, so what the read sees is what a builder's
  # press leaves behind and not what this file decided to commit.
  defp edited(context, line, tag, change) do
    assert {:ok, _outcome} =
             Studio.edit_element(
               context.scope,
               context.project.id,
               %{file: @page, line: line},
               %{tag: tag},
               change
             )

    :ok
  end

  defp agent_edited(context, from, to) do
    path = Path.join(context.root, @page)
    File.write!(path, String.replace(File.read!(path), from, to, global: false))
    {:ok, _id} = Session.checkpoint(context.root, Author.agent(:coder, "run-later"))
    :ok
  end

  describe "the lines a person owns (task 5.2)" do
    test "a file nobody has edited is nobody's", context do
      assert Repository.person_ranges(context.root, @page) == {:ok, []}
    end

    test "one edited element is the one line it is written on", context do
      :ok = edited(context, 2, "h1", %{class: :content, value: "Welcome back"})

      assert Repository.person_ranges(context.root, @page) == {:ok, [%{first: 2, last: 2}]}
    end

    test "two elements the person edited are two ranges, not one span", context do
      :ok = edited(context, 2, "h1", %{class: :content, value: "Welcome back"})
      :ok = edited(context, 5, "p", %{class: :content, value: "Read the manual."})

      assert Repository.person_ranges(context.root, @page) ==
               {:ok, [%{first: 2, last: 2}, %{first: 5, last: 5}]},
             """
             The person's two lines came back as one span covering the lines
             between them. Those lines are the agent's, and telling the next
             run it may not touch them is how a refinement stalls on work
             nobody protected.
             """
    end

    test "🔒 consecutive lines fold into one range", context do
      :ok = edited(context, 2, "h1", %{class: :content, value: "Welcome back"})
      :ok = edited(context, 3, "p", %{class: :content, value: "All of it is running."})

      assert Repository.person_ranges(context.root, @page) == {:ok, [%{first: 2, last: 3}]}
    end
  end

  describe "🔒 the read is the history, not a store anybody maintains (design.md D8)" do
    test "🔒 an agent's later commit does not take the person's lines away", context do
      :ok = edited(context, 2, "h1", %{class: :content, value: "Welcome back"})
      :ok = agent_edited(context, "Read the guide.", "Read the handbook.")

      assert Repository.person_ranges(context.root, @page) == {:ok, [%{first: 2, last: 2}]},
             """
             The person's line stopped being theirs because an agent committed
             afterwards somewhere else in the file.

             `004-FR-066` is per-region, and an implementation that answers
             "who committed last" rather than "who touched this line last"
             passes every single-commit test and loses the protection the
             moment a run does anything at all.
             """
    end

    test "🔒 an agent's line is never the person's", context do
      :ok = agent_edited(context, "Next steps", "What next")

      assert Repository.person_ranges(context.root, @page) == {:ok, []},
             "a line an agent wrote came back as one a person owns"
    end

    # ⚠️ This tells the trailer apart from the address: the commit carries the
    # builder's own name and email and NO trailer, as a `git commit` run in the
    # container by the person leaves behind.
    #
    # Reading the trailer rather than the address keeps a name anybody can set
    # out of a decision about what an agent may rewrite.
    test "🔒 a commit by a person's address but without the trailer is not theirs", context do
      path = Path.join(context.root, @page)
      File.write!(path, String.replace(File.read!(path), "Welcome aboard", "Welcome home"))

      {_output, 0} =
        System.cmd("git", ["commit", "--allow-empty", "-a", "-m", "by hand"],
          cd: context.root,
          env: [
            {"GIT_DIR", Path.join(context.root, ".git")},
            {"GIT_AUTHOR_NAME", "Owner"},
            {"GIT_AUTHOR_EMAIL", "owner@example.com"},
            {"GIT_COMMITTER_NAME", "Owner"},
            {"GIT_COMMITTER_EMAIL", "owner@example.com"}
          ],
          stderr_to_stdout: true
        )

      assert Repository.person_ranges(context.root, @page) == {:ok, []},
             """
             An address decided who owns a line.

             `Axonn.Storage.Author` writes `Axonn-Origin` precisely because an
             address is a display name: a builder's own commit inside their
             container carries the same one and is not an edit the platform
             made on their behalf.
             """
    end
  end

  describe "🔒 what cannot be read is not an empty answer" do
    test "a path the workspace does not hold", context do
      assert {:error, _reason} = Repository.person_ranges(context.root, "lib/absent.heex")
    end

    test "🔒 a path outside the workspace is refused", context do
      assert {:error, _refusal} = Repository.person_ranges(context.root, "../../etc/passwd")
    end
  end
end

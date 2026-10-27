defmodule Lagrange.Storage.Workspace.CheckpointDeniedPathTest do
  @moduledoc """
  A path the platform process cannot
  read is refused by name, with a remedy, rather than as a git exit status.

  ## The failure this is about

  A file the container creates can be root-owned inside a bind mount the
  platform must later stage. `git add --all .` then dies with
  `error: open("lib/x.ex"): Permission denied` and status 128; passed through,
  that is a number: no file, no cause, no remedy. Because git touches every
  path, it arrives on the next checkpoint of any file at all.

  ⚠️ **A mitigation, not the fix.** Running the container as the platform's
  uid is the fix; this stays because a workspace can hold a file put there by
  something else.

  ## ⚠️ Meaningless as root

  Mode `000` denies nobody with uid 0, so under root this module excludes
  itself rather than loosening the assertion; a run as root does not grade it.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- an unreadable path in a checkpoint is refused by name, with a remedy

  alias Lagrange.Storage.Author
  alias Lagrange.Storage.Filesystem
  alias Lagrange.Storage.Workspace.Session

  @uid "id" |> System.cmd(["-u"]) |> elem(0) |> String.trim()

  if @uid == "0" do
    @moduletag :skip
  end

  @agent Author.agent(:coder, "run-4d81")
  @denied "lib/root_wrote_this.ex"

  setup do
    root = Path.join(Filesystem.root(), "denied-#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(root, "lib"))
    {:ok, ^root} = Session.ensure(root)

    on_exit(fn ->
      File.chmod(Path.join(root, @denied), 0o644)
      File.rm_rf(root)
    end)

    %{root: root}
  end

  describe "🔒 4.8 -- a file the platform process cannot read" do
    @tag subject: "Lagrange.Storage.Workspace.Session/refused-name-remedy"
    test "is refused by name, with a remedy", %{root: root} do
      path = Path.join(root, @denied)
      File.write!(path, "defmodule RootWroteThis do\nend\n")
      :ok = File.chmod(path, 0o000)

      assert {:error, {:path_not_accessible, refusal}} = Session.checkpoint(root, @agent)

      # The path, as the workspace names it rather than as an absolute one.
      assert refusal.paths == [@denied]

      # And a remedy: the uid this process is actually running as, something to
      # run, and where the real fix lives.
      assert refusal.remedy =~ "uid #{@uid}"
      assert refusal.remedy =~ "chown"
      assert refusal.remedy =~ @denied
      assert refusal.remedy =~ "D13"
    end

    @tag subject: "Lagrange.Storage.Workspace.Session/ordinary-failures-still-themselves"
    test "and the ordinary failures are still themselves", %{root: root} do
      File.write!(Path.join(root, "lib/ordinary.ex"), "defmodule Ordinary do\nend\n")
      assert {:ok, _sha} = Session.checkpoint(root, @agent)
      assert Session.checkpoint(root, @agent) == :unchanged
    end
  end
end

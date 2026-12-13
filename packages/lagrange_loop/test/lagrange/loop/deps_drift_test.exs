defmodule Lagrange.Loop.DepsDriftTest do
  # protects: coding-loop/FR-804 a dependency bump the server holds no lane
  # for gets a lane pushed to the server; a red one opens one keyed inbox
  # item, a green one none, and a held lane is not opened again.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{DepsDrift, Inbox}
  alias Lagrange.Loop.Store.Event

  @idna %{
    kind: :advisory,
    package: "idna",
    lockfile: "mix.lock",
    project: ".",
    version: "6.1.1",
    target: "6.1.2",
    advisory: "GHSA-idna-idna-idna",
    title: "Unbounded label",
    requirement: nil,
    writer: %{cd: ".", command: "mix deps.update idna"}
  }

  @jason %{
    kind: :breaking,
    package: "jason",
    lockfile: "mix.lock",
    project: ".",
    version: "1.4.4",
    target: "2.0.0",
    advisory: nil,
    title: nil,
    requirement: "~> 1.4",
    writer: nil
  }

  setup %{dir: dir} do
    root =
      repo!(dir, %{},
        files: %{
          "mix.exs" =>
            ~s|defmodule App.MixProject do\n  defp deps, do: [{:jason, "~> 1.4"}]\nend\n|,
          "mix.lock" => ~s|%{"idna": "6.1.1", "jason": "1.4.4"}\n|
        }
      )

    server = Path.join(dir, "server.git")
    git!(dir, ["clone", "-q", "--bare", root, server])
    git!(root, ["remote", "add", "server", server])
    git!(root, ["fetch", "-q", "server"])
    {:ok, root: root, server: server}
  end

  # The lane is a plain worktree from the base; the commands are scripted:
  # `mix deps.update` moves the lock, a gate exits as `gates` says.
  defp drift(ctx, candidates, gates \\ %{}) do
    me = self()

    lane = fn root, name, base ->
      send(me, {:lane, name})
      lane_dir = Path.join(ctx.dir, name)
      git!(root, ["worktree", "add", "-q", "-b", "lane/" <> name, lane_dir, base])
      {:ok, lane_dir}
    end

    run = fn command, cwd, log ->
      send(me, {:ran, command})
      File.write!(log, "ran #{command}\n", [:append])

      case command do
        "mix deps.update " <> package ->
          lock = Path.join(cwd, "mix.lock")

          File.write!(
            lock,
            String.replace(File.read!(lock), ~r/"#{package}": "[^"]*"/, ~s|"#{package}": "next"|)
          )

          0

        "mix " <> gate when gate == "precommit" ->
          Map.get(gates, gate, 0)

        "git " <> args ->
          {_, status} = System.cmd("sh", ["-c", "git " <> args], cd: cwd, stderr_to_stdout: true)
          status
      end
    end

    DepsDrift.run(ctx.root, candidates: fn _root -> {:ok, candidates} end, lane: lane, run: run)
  end

  defp bumps(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "deps_bump")
    |> Ash.read!()
  end

  defp items(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "dependency"))

  @tag scenario: "coding-loop/FR-804/S1"
  test "a green bump opens a lane on the server and no item", ctx do
    assert {:ok, [{"deps-idna-6.1.2", :passed}]} = drift(ctx, [@idna])

    lane = "lane/deps-idna-6.1.2"

    assert [_one] =
             ctx.server |> git!(["rev-list", "main.." <> lane]) |> String.split("\n", trim: true)

    assert git!(ctx.server, ["diff", "--name-only", "main", lane]) == "mix.lock"

    assert [%{data: %{"outcome" => "passed", "package" => "idna", "version" => "6.1.2"}}] =
             bumps(ctx.root)

    refute File.exists?(Path.join(ctx.dir, "deps-idna-6.1.2"))
    assert items(ctx.root) == []
  end

  @tag scenario: "coding-loop/FR-804/S2"
  test "a red bump is pushed and opens one keyed item naming the precommit and its log", ctx do
    assert {:ok, [{"deps-jason-2.0.0", {:failed, "precommit", log}}]} =
             drift(ctx, [@jason], %{"precommit" => 1})

    lane = "lane/deps-jason-2.0.0"
    assert git!(ctx.server, ["show", lane <> ":mix.exs"]) =~ ~s|{:jason, "~> 2.0"}|
    assert File.read!(log) =~ "ran mix precommit"

    assert [%{data: %{"outcome" => "failed", "step" => "precommit", "log" => ^log}}] =
             bumps(ctx.root)

    assert [item] = items(ctx.root)
    assert item.key == "deps:jason:2.0.0"
    assert item.reason =~ "precommit"
    assert item.evidence == log
  end

  @tag scenario: "coding-loop/FR-804/S3"
  test "a lane the server holds is not opened again", ctx do
    git!(ctx.root, ["push", "-q", "server", "main:refs/heads/lane/deps-idna-6.1.2"])

    assert {:ok, [{"deps-idna-6.1.2", :held}]} = drift(ctx, [@idna], %{"precommit" => 1})

    refute_received {:lane, _}
    refute_received {:ran, _}
    assert bumps(ctx.root) == []
    assert items(ctx.root) == []
  end
end

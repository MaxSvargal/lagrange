defmodule Lagrange.Loop.DepsStampTest do
  # protects: coding-loop/FR-741 the watch goes on ticking, starting and
  # delivering on the build it runs while the deps and the build of a moved
  # mix.lock are made beside it, and switches only to a build that is made;
  # coding-loop/FR-12294 no step moves the checkout to that lock before.
  # A compact case: the subject is one watch process over a git checkout, which no
  # declaration states.
  use Lagrange.Loop.Case, async: true

  alias Gatehouse.OpenSpec.Land.Store
  alias Lagrange.Loop.{Git, Inbox, NextBuild, Status, UnitManager}

  @a String.duplicate("1", 40)
  @b String.duplicate("2", 40)
  @c String.duplicate("3", 40)

  defp lock(sha, idna \\ "6.1.0"),
    do: """
    %{
      "idna": {:hex, :idna, "#{idna}", [:rebar3]},
      "lagrange": {:git, "https://example.com/lagrange.git", "#{sha}", [ref: "#{sha}"]},
    }
    """

  # The watch's checkout at pin A, its deps and build made and stamped at its commit.
  defp built!(dir, changes \\ %{"c" => planned()}) do
    {product, clone} =
      cloned!(dir, changes, %{"mix.lock" => lock(@a), ".gitignore" => "/_build\n/deps\n"})

    made(clone)
    NextBuild.stamp(clone)
    {product, clone}
  end

  # What a fetch and a compile leave: the commit they ran at.
  defp made(dir) do
    for name <- ["deps", "_build"], do: write!(dir, name <> "/made", Git.commit(dir, "HEAD"))
  end

  defp made_at(root),
    do: for(name <- ["deps", "_build"], do: File.read!(Path.join([root, name, "made"])))

  defp deps_item(root), do: Inbox.keyed(root, "deps:clone")

  # A `mix deps.get` that answers only once the test sends `result` to it.
  defp held_get do
    test = self()

    fn dir ->
      send(test, {:fetching, self(), Git.commit(dir, "HEAD")})

      receive do
        {:fetched, result} -> result
      end
    end
  end

  # A `mix compile` that tells the test and makes the build.
  defp compile(result \\ {"", 0}) do
    test = self()

    fn ["compile"], dir ->
      send(test, {:compiling, self(), Git.commit(dir, "HEAD")})
      made(dir)
      result
    end
  end

  defp units(dir), do: UnitManager.manager!(dir, [])
  defp path(bin), do: bin <> ":" <> System.get_env("PATH")

  @tag scenario: "coding-loop/FR-741/S1"
  test "a lock moved by a landing two commits back is fetched once, then the watch restarts",
       %{dir: dir} do
    {product, clone} = built!(dir)
    lands!(product, %{"mix.lock" => lock(@a, "6.1.1")})
    new = lands!(product, %{"notes.txt" => "the lock stays\n"})
    git!(clone, ["pull", "-q", "--ff-only"])
    test = self()

    get = fn dir ->
      send(test, {:fetched, Git.commit(dir, "HEAD")})
      :ok
    end

    opts = [pin: @a, deps_get: get, cmd: compile()]
    assert ticked(clone, opts) == :restart
    assert_received {:fetched, ^new}
    refute_received {:fetched, _}
    assert made_at(clone) == [new, new]

    # The watch that starts again finds the deps and the build of its commit.
    assert %{} = tick(clone, opts)
    refute NextBuild.behind?(clone)
    refute_received {:fetched, _}
  end

  @tag scenario: "coding-loop/FR-741/S2"
  test "a failed fetch is named and a delivery starts on the deps there are", %{dir: dir} do
    {product, clone} = built!(dir, %{})
    lands!(product, %{"mix.lock" => lock(@a, "6.1.1")})
    git!(clone, ["pull", "-q", "--ff-only"])
    bin = units(dir)
    failed = fn _dir -> {:error, "** (Mix) could not resolve host hex.pm"} end
    opts = [pin: @a, start: :unit, path: path(bin), cmd: compile()]

    assert %{} = ticked(clone, [deps_get: failed] ++ opts)
    assert deps_item(clone).reason =~ "could not resolve host"
    assert Status.report(clone) =~ "could not resolve host"

    # Each later tick tries again, in one item.
    run = answered!(clone, "d")
    assert %{} = ticked(clone, [deps_get: failed] ++ opts)
    assert [command] = UnitManager.commands(bin)
    assert command =~ "--no-deps-check"
    assert command =~ "lagrange.loop deliver " <> String.slice(run.id, 0, 8)

    assert ticked(clone, [deps_get: fn _dir -> :ok end] ++ opts) == :restart
    assert deps_item(clone) == nil
    refute Status.report(clone) =~ "could not resolve host"
  end

  @tag scenario: "coding-loop/FR-741/S3"
  test "a move onto a new pin stops no tick, start or delivery and switches once it is built",
       %{dir: dir} do
    {product, clone} = built!(dir)
    old = Git.commit(clone, "HEAD")
    opts = [pin: @a, deps_get: held_get(), cmd: compile()]

    # Pin B lands. The tick that sees it starts the ready change on the old commit.
    b = lands!(product, %{"mix.lock" => lock(@b)})
    assert %{start: [["c"]]} = tick(clone, opts)
    assert_receive {:fetching, first, ^b}
    assert_received {:started, "code", ["c"], started}
    assert started[:loop].commit == old

    # Pin C lands during the fetch: only the newest is made, with no restart between.
    c = lands!(product, %{"mix.lock" => lock(@c)})
    assert %{} = tick(clone, opts)
    refute Process.alive?(first)
    assert_receive {:fetching, second, ^c}

    # An answer that comes during the fetch is delivered by the next tick.
    answered!(clone, "d")
    assert %{} = tick(clone, opts)
    assert_received {:started, "deliver", ["d"], _}
    assert Git.commit(clone, "HEAD") == old
    assert made_at(clone) == [old, old]
    assert Process.alive?(second)

    # The build is there: the next tick switches, having run neither step itself.
    send(second, {:fetched, :ok})
    assert ticked(clone, opts) == :restart
    assert_received {:compiling, pid, ^c}
    assert pid != self()
    refute_received {:compiling, _, _}
    refute_received {:fetching, _, _}
    assert Git.commit(clone, "HEAD") == c
    assert made_at(clone) == [c, c]
    assert Inbox.keyed(clone, "pin:main").reason =~ @c

    # The watch that starts again on pin C ticks at once.
    assert %{} = tick(clone, Keyword.put(opts, :pin, @c))
    refute_received {:fetching, _, _}
    refute_received {:compiling, _, _}
    assert Inbox.keyed(clone, "pin:main") == nil
  end

  @tag scenario: "coding-loop/FR-741/S2"
  test "a new pin that does not compile leaves the old build running with one item",
       %{dir: dir} do
    {product, clone} = built!(dir)
    old = Git.commit(clone, "HEAD")

    red =
      "== Compilation error in file lib/a.ex ==\n** (CompileError) lib/a.ex:1: undefined x/0\n"

    opts = [pin: @a, deps_get: fn _dir -> :ok end]

    b = lands!(product, %{"mix.lock" => lock(@b)})
    broken = opts ++ [cmd: compile({red, 1})]
    assert %{} = ticked(clone, broken)
    assert deps_item(clone).reason =~ "undefined x/0"
    assert deps_item(clone).reason =~ String.slice(b, 0, 12)
    assert_received {:compiling, _, ^b}
    assert_received {:started, "code", ["c"], _}

    # A compiler error is the tree's: the same tree is not built again, and the
    # tick that reads it still delivers.
    answered!(clone, "d")
    assert %{} = tick(clone, broken)
    assert_received {:started, "deliver", ["d"], _}
    refute_received {:compiling, _, _}
    assert Git.commit(clone, "HEAD") == old
    assert made_at(clone) == [old, old]

    fixed = lands!(product, %{"lib/a.ex" => "fixed"})
    assert ticked(clone, opts ++ [cmd: compile()]) == :restart
    assert made_at(clone) == [fixed, fixed]
    assert deps_item(clone) == nil
  end

  defmodule Units do
    @moduledoc false
    def turns(_root, _opts), do: 0
    def run(_argv, _opts), do: {"", 0}
  end

  @tag scenario: "coding-loop/FR-12294/S2"
  test "landed loop code with another lock moves no checkout before its build", %{dir: dir} do
    {product, clone} = built!(dir, %{})
    old = Git.commit(clone, "HEAD")

    b =
      lands!(product, %{"mix.lock" => lock(@b), "packages/lagrange_loop/lib/x.ex" => "landed\n"})

    git!(product, ["update-ref", "refs/heads/green", b])
    git!(clone, ["fetch", "-q", "origin"])
    Store.log(Store.dir(clone), %{"branch" => "loop/x", "outcome" => "landed", "merge" => b})
    follow = [units: Units, compile: ["true"], unit: "lagrange-loop-product"]

    assert %{} = tick(clone, pin: @a, deps_get: held_get(), cmd: compile(), code_follow: follow)
    assert_receive {:fetching, _, ^b}
    assert Git.commit(clone, "HEAD") == old
    assert made_at(clone) == [old, old]
  end
end

defmodule Lagrange.Loop.WatchPinTest do
  # protects: coding-loop/FR-319 the watch reads a product's loop settings
  # only with the code of the same commit.
  # protects: coding-loop/FR-569 a moved mix.lock fetches the dependencies
  # beside the running watch and restarts it before it runs on them.
  # protects: coding-loop/FR-1940 a checkout at another pin than the running
  # code restarts the watch, whoever moved it.
  # protects: coding-loop/FR-2258 a checkout off its base branch goes back on
  # it or holds, and a restart that changed no pin holds instead of exiting.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Git, Inbox}

  @a "1111111111111111111111111111111111111111"
  @b "2222222222222222222222222222222222222222"
  @rejected "[extensions: [Lagrange.Loop.Config], loop: [no_such_setting: true]]\n"

  defp lock(sha),
    do: """
    %{
      "lagrange": {:git, "https://example.com/lagrange.git", "#{sha}", [ref: "#{sha}"]},
    }
    """

  defp hex(lock, version),
    do:
      String.replace(lock, "%{\n", "%{\n  \"idna\": {:hex, :idna, \"#{version}\", [:rebar3]},\n")

  # A product (the upstream) and the watch's clone of it, both at pin A.
  defp clone!(dir, lock \\ lock(@a)),
    do: cloned!(dir, %{"c" => planned()}, %{"mix.lock" => lock})

  defp pin_items(root), do: items(root, "pin:main")
  defp deps_items(root), do: items(root, "deps:clone")
  defp items(root, key), do: root |> Inbox.items() |> Enum.filter(&(&1.key == key))

  # The `deps.get` seam: records the checkout's HEAD when it runs and answers `result`.
  defp deps_get(result) do
    test = self()

    fn dir ->
      send(test, {:deps_get, Git.commit(dir, "HEAD")})
      result
    end
  end

  @tag scenario: "coding-loop/FR-319/S1"
  test "a new pin stops the watch before it reads the settings", %{dir: dir} do
    {seed, clone} = clone!(dir)
    old = Git.commit(clone, "HEAD")
    new = lands!(seed, %{"mix.lock" => lock(@b), ".gatehouse.exs" => @rejected})

    assert ticked(clone, pin: @a, deps_get: deps_get(:ok)) == :restart

    assert_received {:deps_get, ^new}
    # The ticks before the restart ran on the old commit, whose settings are readable.
    assert_received {:started, "code", ["c"], [_ | _] = started}
    assert started[:loop].commit == old
    assert [item] = pin_items(clone)
    assert item.reason =~ @a
    assert item.reason =~ @b
    assert item.reason =~ String.slice(new, 0, 12)
    refute old == new
    assert Git.commit(clone, "HEAD") == new
  end

  @tag scenario: "coding-loop/FR-319/S2"
  test "a failed fetch keeps the old code running", %{dir: dir} do
    {seed, clone} = clone!(dir)
    old = Git.commit(clone, "HEAD")
    new = lands!(seed, %{"mix.lock" => lock(@b)})
    fetch = deps_get({:error, "** (Mix) could not fetch lagrange"})

    for _ <- 1..2 do
      assert %{waiting: _} = ticked(clone, pin: @a, deps_get: fetch)
      assert Git.commit(clone, "HEAD") == old
      assert [item] = deps_items(clone)
      assert item.reason =~ "could not fetch"
      assert item.reason =~ String.slice(new, 0, 12)
      assert pin_items(clone) == []
    end

    assert_received {:deps_get, ^new}
    assert_received {:deps_get, ^new}
    refute_received {:deps_get, _}
    assert_received {:started, "code", ["c"], [_ | _] = started}
    assert started[:loop].commit == old

    # A later fetch succeeds; the watch started again on pin B closes the item on its first tick.
    assert ticked(clone, pin: @a, deps_get: deps_get(:ok)) == :restart
    assert_received {:deps_get, ^new}
    assert [_] = pin_items(clone)
    assert deps_items(clone) == []
    tick(clone, pin: @b, deps_get: fetch)
    assert Git.commit(clone, "HEAD") == new
    assert pin_items(clone) == []
    refute_received {:deps_get, _}
  end

  @tag scenario: "coding-loop/FR-319/S3"
  test "unreadable settings are a reason, not a crash", %{dir: dir} do
    root =
      repo!(dir, %{"c" => planned()},
        config: "[no_such_setting: true]",
        files: %{"mix.lock" => lock(@a)}
      )

    for _ <- 1..2 do
      decision = tick(root, pin: @a)
      assert [{_, reason}] = decision.waiting
      assert reason =~ "no_such_setting"
      assert decision.start == []
    end

    refute_received {:started, _, _, _}
    assert [item] = pin_items(root)
    assert item.reason =~ "no_such_setting"
  end

  @tag scenario: "coding-loop/FR-569/S1"
  test "a moved lock with no pin fetches and restarts", %{dir: dir} do
    {seed, clone} = clone!(dir, hex("%{\n}\n", "6.1.0"))
    new = lands!(seed, %{"mix.lock" => hex("%{\n}\n", "6.1.1")})

    assert ticked(clone, pin: nil, deps_get: deps_get(:ok)) == :restart

    assert_received {:deps_get, ^new}
    assert_received {:started, "code", ["c"], [_ | _] = started}
    refute started[:loop].commit == new
    assert Git.commit(clone, "HEAD") == new
    assert pin_items(clone) == []
  end

  @tag scenario: "coding-loop/FR-569/S2"
  test "a failed fetch of a moved lock holds the old commit", %{dir: dir} do
    {seed, clone} = clone!(dir)
    old = Git.commit(clone, "HEAD")
    new = lands!(seed, %{"mix.lock" => hex(lock(@a), "6.1.1")})
    fetch = deps_get({:error, "** (Mix) could not fetch idna"})

    for _ <- 1..2 do
      assert %{waiting: _} = ticked(clone, pin: @a, deps_get: fetch)
      assert Git.commit(clone, "HEAD") == old
      assert [item] = deps_items(clone)
      assert item.reason =~ "could not fetch idna"
      assert item.reason =~ String.slice(new, 0, 12)
    end

    assert_received {:deps_get, ^new}
    assert_received {:deps_get, ^new}
    refute_received {:deps_get, _}
    assert_received {:started, "code", ["c"], [_ | _] = started}
    assert started[:loop].commit == old
  end

  @tag scenario: "coding-loop/FR-569/S3"
  test "an unchanged lock moves the checkout without a fetch", %{dir: dir} do
    {seed, clone} = clone!(dir)
    new = lands!(seed, %{"notes.txt" => "no lock change\n"})

    tick(clone, pin: @a, deps_get: deps_get(:ok))

    assert Git.commit(clone, "HEAD") == new
    refute_received {:deps_get, _}
    assert pin_items(clone) == []
  end

  defp moved!(clone), do: git!(clone, ["pull", "-q", "--ff-only"])

  @tag scenario: "coding-loop/FR-1940/S1"
  test "a checkout moved by another path onto a new pin restarts the watch", %{dir: dir} do
    {seed, clone} = clone!(dir)
    new = lands!(seed, %{"mix.lock" => lock(@b)})
    moved!(clone)

    assert ticked(clone, pin: @a, deps_get: deps_get(:ok)) == :restart

    assert_received {:deps_get, ^new}
    assert_received {:started, "code", ["c"], _}
    assert [item] = pin_items(clone)
    assert item.reason =~ @a
    assert item.reason =~ @b
    assert Git.commit(clone, "HEAD") == new
  end

  @tag scenario: "coding-loop/FR-1940/S2"
  test "a failed fetch of a moved checkout is one item and the ticks go on", %{dir: dir} do
    {seed, clone} = clone!(dir)
    new = lands!(seed, %{"mix.lock" => lock(@b)})
    moved!(clone)
    fetch = deps_get({:error, "** (Mix) could not fetch lagrange"})

    for _ <- 1..2 do
      assert %{waiting: _} = ticked(clone, pin: @a, deps_get: fetch)
      assert Git.commit(clone, "HEAD") == new
      assert [item] = deps_items(clone)
      assert item.reason =~ "could not fetch"
    end

    assert_received {:deps_get, ^new}
    assert_received {:deps_get, ^new}
    refute_received {:deps_get, _}
    assert_received {:started, "code", ["c"], _}
  end

  @tag scenario: "coding-loop/FR-1940/S3"
  test "the running pin is the commit the code was compiled from", %{dir: dir} do
    compiled = Lagrange.Loop.Build.commit()
    {seed, clone} = clone!(dir, lock(compiled))
    tick(clone, deps_get: deps_get(:ok))
    refute_received {:deps_get, _}
    new = lands!(seed, %{"mix.lock" => lock(@b)})
    moved!(clone)

    assert ticked(clone, deps_get: deps_get(:ok)) == :restart

    assert_received {:deps_get, ^new}
    assert [item] = pin_items(clone)
    assert item.reason =~ compiled
    assert item.reason =~ @b
  end

  defp detach!(clone), do: git!(clone, ["checkout", "-q", "--detach", "HEAD"])
  defp head(clone), do: Git.run(clone, ["symbolic-ref", "-q", "--short", "HEAD"])

  @tag scenario: "coding-loop/FR-2258/S1"
  test "a detached clean checkout goes back on its base and follows it", %{dir: dir} do
    # landed files                 | restarts
    for {row, files, restarts?} <- [
          {"notes", %{"notes.txt" => "no lock change\n"}, false},
          {"pin", %{"mix.lock" => lock(@b)}, true}
        ] do
      {seed, clone} = clone!(Path.join(dir, row))
      detach!(clone)
      new = lands!(seed, files)
      ended = ticked(clone, pin: @a, deps_get: deps_get(:ok))
      assert ended == :restart == restarts?, row

      if restarts? do
        assert_received {:deps_get, ^new}
      else
        refute_received {:deps_get, _}
      end

      assert head(clone) == {:ok, "main"}, row
      assert Git.commit(clone, "HEAD") == new, row
    end
  end

  @tag scenario: "coding-loop/FR-2258/S2"
  test "a detached dirty checkout holds the tick with one item and no restart", %{dir: dir} do
    {seed, clone} = clone!(dir)
    old = Git.commit(clone, "HEAD")
    detach!(clone)
    write!(clone, "mix.lock", lock(@a) <> "\n")
    lands!(seed, %{"mix.lock" => lock(@b)})

    for _ <- 1..2 do
      decision = tick(clone, pin: @a, deps_get: deps_get(:ok))
      assert [{"HEAD", reason}] = decision.waiting
      assert reason =~ clone
      assert decision.start == []
      assert Git.commit(clone, "HEAD") == old
      assert [item] = pin_items(clone)
      assert item.reason =~ clone
    end

    refute_received {:deps_get, _}
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-2258/S3"
  test "a restart onto the pins of the last one holds instead of exiting", %{dir: dir} do
    {seed, clone} = clone!(dir)
    new = lands!(seed, %{"mix.lock" => lock(@b)})
    moved!(clone)

    assert ticked(clone, pin: @a, deps_get: deps_get(:ok)) == :restart
    assert_received {:deps_get, ^new}

    decision = tick(clone, pin: @a, deps_get: deps_get(:ok))
    assert [{"mix.lock", reason}] = decision.waiting
    assert reason =~ "same pins"
    assert decision.start == []
    # The build is there already: the hold fetches nothing again.
    refute_received {:deps_get, _}
    assert [item] = pin_items(clone)
    assert item.reason =~ "same pins"

    tick(clone, pin: @b, deps_get: deps_get(:ok))
    assert pin_items(clone) == []
  end

  @tag scenario: "coding-loop/FR-2258/S4"
  test "a watch on the runtime its host declares goes on at another pin", %{dir: dir} do
    # runtime under the home                     | holds
    for {row, src, holds?} <- [
          {"declared", ".local/share/lagrange/clone/src", false},
          {"other", ".local/share/lagrange/other/src", true}
        ] do
      home = Path.join(dir, row)
      {seed, clone} = clone!(home)
      env = %{"HOME" => home, "LAGRANGE_PATH" => Path.join(home, src)}
      opts = [pin: @a, deps_get: deps_get(:ok), runtime: [env: env, unit: "seat-watch"]]

      # The lock of the new commit pins B: its deps are fetched and the service starts once more.
      lands!(seed, %{"mix.lock" => lock(@b)})
      if holds?, do: moved!(clone)
      assert ticked(clone, opts) == :restart, row

      held? = match?([{"mix.lock", _}], tick(clone, opts).waiting)
      assert held? == holds?, row
      assert pin_items(clone) != [] == holds?, row
    end
  end
end

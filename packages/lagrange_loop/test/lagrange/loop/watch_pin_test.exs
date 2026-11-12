defmodule Lagrange.Loop.WatchPinTest do
  # protects: coding-loop/FR-319 the watch reads a product's loop settings
  # only with the code of the same commit.
  use Lagrange.Loop.Case, async: false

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

  # A product (the upstream) and the watch's clone of it, both at pin A.
  defp clone!(dir) do
    seed = repo!(dir, %{"c" => planned()}, files: %{"mix.lock" => lock(@a)})
    clone = Path.join(dir, "clone")
    git!(dir, ["clone", "-q", seed, clone])
    git!(clone, ["config", "user.email", "loop@example.com"])
    git!(clone, ["config", "user.name", "Loop"])
    git!(clone, ["config", "commit.gpgsign", "false"])
    {seed, clone}
  end

  defp land!(seed, files) do
    for {path, body} <- files, do: write!(seed, path, body)
    git!(seed, ["add", "-A"])
    git!(seed, ["commit", "-q", "-m", "bump"])
    Git.commit(seed, "HEAD")
  end

  defp pin_items(root), do: root |> Inbox.items() |> Enum.filter(&(&1.key == "pin:main"))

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
    new = land!(seed, %{"mix.lock" => lock(@b), ".gatehouse.exs" => @rejected})

    assert catch_exit(tick(clone, pin: @a, deps_get: deps_get(:ok))) == {:shutdown, 75}

    assert_received {:deps_get, ^new}
    refute_received {:started, _, _, _}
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
    new = land!(seed, %{"mix.lock" => lock(@b)})
    fetch = deps_get({:error, "** (Mix) could not fetch lagrange"})

    for _ <- 1..2 do
      decision = tick(clone, pin: @a, deps_get: fetch)
      assert decision.start == []
      assert Git.commit(clone, "HEAD") == old
      assert [item] = pin_items(clone)
      assert item.reason =~ "could not fetch"
    end

    assert_received {:deps_get, ^new}
    assert_received {:deps_get, ^new}
    refute_received {:deps_get, _}
    refute_received {:started, _, _, _}

    # The watch started again on pin B closes the item on its first tick.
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
end

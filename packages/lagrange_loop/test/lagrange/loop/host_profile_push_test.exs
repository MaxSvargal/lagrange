# protects: coding-loop/FR-1545 a loop under a host profile with `push: true` pushes each landing to its mirror
defmodule Lagrange.Loop.HostProfilePushTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, HostProfile}
  alias Lagrange.Loop.Store.Event

  @req "x/FR-#{200 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  defp world(dir, config, push \\ true) do
    File.write!(LagrangeTestKit.Env.get("LAGRANGE_LOOP_HOST"), "[push: #{push}]")

    change =
      planned("status: approved\n", %{
        tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]),
        spec: @spec_text,
        radius: "coupled"
      })

    root = repo!(Path.join(dir, "loop"), %{"c" => change}, config: config)
    origin = Path.join(dir, "origin.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["push", "-q", "origin", "main"])
    git!(root, ["fetch", "-q", "origin"])
    git!(root, ["switch", "-q", "--detach"])
    {root, origin}
  end

  @tag scenario: "coding-loop/FR-1545/S1"
  test "a landing under the profile's push moves the mirror and records it", %{dir: dir} do
    {root, origin} = world(dir, "[finish_gate: \"precommit\"]")

    {{:ok, :converged, _loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [verdict("pass")])

    assert [%{data: %{"pushed" => true}}] =
             Event |> Ash.read!() |> Enum.filter(&(&1.kind == "landed"))

    assert git!(origin, ["rev-parse", "main"]) == git!(root, ["rev-parse", "refs/heads/main"])
  end

  test "coding-loop/FR-1545 the repository's own push: wins over the profile's", %{dir: dir} do
    {root, _origin} = world(dir, "[push: false]")
    assert Config.load(root)[:push] == false
  end

  test "coding-loop/FR-1545 an origin that is no path on the host stays unpushed", %{dir: dir} do
    {root, _origin} = world(dir, "[]")
    assert Config.load(root)[:push] == true

    git!(root, ["remote", "set-url", "origin", "git@example.test:shop.git"])
    assert Config.load(root)[:push] == nil
  end

  test "coding-loop/FR-1545 the profile holds a boolean push:", %{dir: dir} do
    path = LagrangeTestKit.Env.get("LAGRANGE_LOOP_HOST")
    File.write!(path, "[push: false]")
    assert {:ok, %{push: false}} = HostProfile.load(dir)

    File.write!(path, "[push: 1]")
    assert {:error, reason} = HostProfile.load(dir)
    assert reason =~ "`push`"
  end
end

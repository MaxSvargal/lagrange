defmodule Lagrange.Loop.DepsRefreshTriggerTest do
  # protects: coding-loop/FR-577 an audit finding on the base starts the
  # dependency refresh at once, once per package and advisory.
  use Lagrange.Loop.Case, async: true

  @advisory "EEF-CVE-2026-117678"

  defp refresh do
    test = self()
    [refresh: fn root, finding -> send(test, {:refresh, root, finding}) end]
  end

  defp finding!(root, lane, advisory \\ @advisory) do
    data = %{
      "base" => commit(root, "HEAD"),
      "package" => "idna",
      "advisory" => advisory,
      "lock" => "mix.lock"
    }

    :ok =
      Gatehouse.Events.append(root, "deps_base_finding", data,
        source: "deps.audit",
        test: false,
        context: %{"lane" => lane}
      )
  end

  @tag scenario: "coding-loop/FR-577/S1"
  test "two lanes' findings of one advisory start one refresh, in the first tick", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    finding!(root, "lane-a")
    finding!(root, "lane-b")

    tick(root, deps_refresh: refresh())

    assert_received {:refresh, ^root, %{package: "idna", advisory: @advisory, lock: "mix.lock"}}
    refute_received {:refresh, _, _}

    tick(root, deps_refresh: refresh())
    refute_received {:refresh, _, _}
  end

  @tag scenario: "coding-loop/FR-577/S1"
  test "a second advisory for the same package starts its own refresh", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    finding!(root, "lane-a")
    tick(root, deps_refresh: refresh())
    assert_received {:refresh, ^root, %{advisory: @advisory}}

    finding!(root, "lane-b", "GHSA-idna-idna-idna")
    tick(root, deps_refresh: refresh())

    assert_received {:refresh, ^root, %{package: "idna", advisory: "GHSA-idna-idna-idna"}}
    refute_received {:refresh, _, _}
  end

  @tag scenario: "coding-loop/FR-577/S1"
  test "a red deps.audit verdict on the base starts the refresh", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    :ok =
      Gatehouse.Verdicts.record(root, %{
        tree: git!(root, ["rev-parse", "HEAD^{tree}"]),
        gate: "precommit",
        status: "failed",
        failed: [
          %{
            "step" => "deps.audit",
            "finding" =>
              "deps.audit:\n  mix.lock: idna 6.1.1: #{@advisory} Punycode; patched in 6.1.2"
          }
        ]
      })

    tick(root, deps_refresh: refresh())

    assert_received {:refresh, ^root, %{package: "idna", advisory: @advisory, lock: "mix.lock"}}
  end

  test "with no refresh set the finding waits and stays unstarted", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    finding!(root, "lane-a")

    assert {:waiting, _reason} = tick(root).deps_refresh

    tick(root, deps_refresh: refresh())
    assert_received {:refresh, ^root, %{package: "idna"}}
  end
end

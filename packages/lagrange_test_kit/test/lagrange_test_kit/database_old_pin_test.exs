defmodule LagrangeTestKit.DatabaseOldPinTest do
  @moduledoc """
  What an old pin left on a machine still goes (`testing/FR-919`). Every case drives a
  stub runner: a real daemon holds somebody's live containers.
  """
  use ExUnit.Case, async: true

  alias LagrangeTestKit.Database

  defp exited_pid do
    {output, 0} = System.cmd("sh", ["-c", "echo $$"])
    String.trim(output)
  end

  defp runner(listings, state \\ "false\t2026-01-01T00:00:00Z") do
    test = self()

    fn "docker", args, _opts ->
      send(test, {:ran, args})

      case args do
        ["ps", "-a", "--filter", "label=" <> filter | _] -> {Map.get(listings, filter, ""), 0}
        ["inspect", "--format", "{{.State.Running}}" <> _, _id] -> {state <> "\n", 0}
        ["inspect" | _] -> {"", 0}
        ["volume", "ls" | _] -> {"", 0}
        ["rm" | _] -> {"", 0}
      end
    end
  end

  describe "a test server of an exited run" do
    @tag subject: "LagrangeTestKit.Database.reap_servers/1/current-label"
    test "goes under the current label" do
      listings = %{"lagrange.test.server=own" => "c1\t#{exited_pid()}\n"}

      assert Database.reap_servers(runner(listings)) == :ok
      assert_received {:ran, ["rm", "-f", "-v", "c1"]}
    end

    @tag subject: "LagrangeTestKit.Database.reap_servers/1/old-label"
    test "goes under the old pin's label" do
      listings = %{"axonn.test.server=own" => "c2\t#{exited_pid()}\n"}

      assert Database.reap_servers(runner(listings)) == :ok

      assert_received {:ran,
                       ["ps", "-a", "--filter", "label=axonn.test.server=own", "--format", format]}

      assert format =~ "axonn.test.owner"
      assert_received {:ran, ["rm", "-f", "-v", "c2"]}
    end

    @tag subject: "LagrangeTestKit.Database.reap_servers/1/old-label-live-owner"
    test "stays while its old-pin owner lives" do
      listings = %{"axonn.test.server=own" => "c2\t#{System.pid()}\n"}

      assert Database.reap_servers(runner(listings)) == :ok
      refute_received {:ran, ["rm" | _]}
    end
  end

  describe "a container under the old worktree label" do
    @tag subject: "LagrangeTestKit.Database.reap_servers/1/worktree-label-exited"
    test "goes once it has exited" do
      listings = %{"axonn.worktree" => "c3\tsome-worktree\n"}

      assert Database.reap_servers(runner(listings)) == :ok
      assert_received {:ran, ["rm", "-f", "-v", "c3"]}
    end

    @tag subject: "LagrangeTestKit.Database.reap_servers/1/worktree-label-running"
    test "stays while it runs" do
      listings = %{"axonn.worktree" => "c3\tsome-worktree\n"}

      assert Database.reap_servers(runner(listings, "true\t0001-01-01T00:00:00Z")) == :ok
      refute_received {:ran, ["rm" | _]}
    end
  end

  describe "a database on the shared server" do
    @tag subject: "LagrangeTestKit.Database.dead_run_databases/2/old-prefix"
    test "goes under the old pin's prefix once its run is gone" do
      names = ["axonn_test_123_abc", "axonn_test_456_abc_derived", "axonn_test_789_abc"]

      assert Database.dead_run_databases(names, &(&1 == 789)) ==
               ["axonn_test_123_abc", "axonn_test_456_abc_derived"]
    end

    @tag subject: "LagrangeTestKit.Database.dead_run_databases/2/current-prefix"
    test "goes under the current prefix, and a name of neither stays" do
      names = ["lagrange_test_123_abc", "axonn_prod", "axonn_test", "shop_test_123_abc"]

      assert Database.dead_run_databases(names, fn _pid -> false end) == ["lagrange_test_123_abc"]
    end
  end

  describe "a template on the shared server" do
    @tag subject: "LagrangeTestKit.Database.templates/1/both-prefixes"
    test "is read under either prefix, and only as a template" do
      rows = [
        ["lagrange_tpl_a", true, "1"],
        ["axonn_tpl_b", true, "2"],
        ["axonn_tpl_c", false, "3"],
        ["template1", true, nil]
      ]

      assert Database.templates(rows) == [{"lagrange_tpl_a", "1"}, {"axonn_tpl_b", "2"}]
    end
  end
end

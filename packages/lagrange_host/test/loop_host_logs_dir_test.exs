# protects: the account's logs directory reaches one state in the first converge and keeps it: shared with the loop group, mode 2775, when the account has pool users, the account's own 0755 otherwise, and the directories above the prepush and lane-gate clones stay 0755 (deployment/FR-407/S1, S2)
defmodule LagrangeHost.LoopHostLogsDirTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import Bitwise
  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]

  defp mode(path), do: File.stat!(path).mode &&& 0o7777
  defp logs(dir), do: Path.join(home(dir, "dev1"), "loops/logs")

  defp converge_marked(dir, claude) do
    converge(dir, %{"name" => "dev1"},
      repos: @marked,
      claude: claude,
      tasks: ~w(accounts_exist.yml retire.yml mirrors.yml checkouts.yml)
    )
  end

  describe "deployment/FR-407/S1" do
    @describetag scenario: "deployment/FR-407/S1"

    test "an account with a pool user gets the shared logs directory at once and the second converge changes nothing",
         %{tmp_dir: dir} do
      seed_clone(dir, seed_mirror(dir))
      claude = [%{"name" => "dev1"}, %{"user" => "dev2"}]

      {first, 0} = converge_marked(dir, claude)
      assert mode(logs(dir)) == 0o2775, first
      assert File.stat!(logs(dir)).gid == File.stat!(clone(dir, "dev1")).gid

      {again, 0} = converge_marked(dir, claude)
      assert again =~ "changed=0", again
      assert mode(logs(dir)) == 0o2775

      for above <- ~w(prepush lane-gate) do
        assert mode(Path.join(home(dir, "dev1"), above)) == 0o755, above
      end
    end
  end

  describe "deployment/FR-407/S2" do
    @describetag scenario: "deployment/FR-407/S2"

    test "an account without a pool user keeps a private logs directory and the second converge changes nothing",
         %{tmp_dir: dir} do
      seed_clone(dir, seed_mirror(dir))

      {first, 0} = converge_marked(dir, [%{"name" => "dev1"}])
      assert mode(logs(dir)) == 0o755, first

      {again, 0} = converge_marked(dir, [%{"name" => "dev1"}])
      assert again =~ "changed=0", again
      assert mode(logs(dir)) == 0o755
    end
  end
end

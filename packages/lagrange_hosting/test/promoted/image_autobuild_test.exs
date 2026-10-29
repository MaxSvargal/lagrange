# change is archived, and this one's behaviour had no other home in the daily
# suite, so the file itself is the promotion target.

defmodule Lagrange.Hosting.Promoted.ImageAutobuildTest do
  @moduledoc """
  The fullstack image is built in the background at boot when it is absent, and
  only where it can be (`sandbox/FR-109/S4`, `S5`).

  The runner is a parameter, so what is graded is the decision and the argv it
  would have run; no daemon is reached.
  """
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Hosting.FullstackImage
  alias Lagrange.Hosting.FullstackImage.Builder

  @docker %{docker: ExSandbox.Mechanism.Docker}

  defp recorder(inspect_status, build_status \\ 0) do
    test = self()

    fn "docker", args, _opts ->
      send(test, {:ran, args})

      case args do
        ["image", "inspect" | _] -> {"", inspect_status}
        ["build" | _] -> {"boom", build_status}
      end
    end
  end

  defp calls(acc \\ []) do
    receive do
      {:ran, args} -> calls([args | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  describe "a node that can build" do
    @describetag scenario: "sandbox/FR-109/S4"

    test "builds the absent image from the recipe and logs it" do
      log =
        capture_log(fn ->
          assert Builder.run(run: recorder(1), mechanisms: @docker, dockerfile?: true) == :built
        end)

      image = FullstackImage.image()

      assert [
               ["image", "inspect", ^image],
               ["build", "-f", "docker/Dockerfile.sandbox-fullstack", "-t", ^image, "."]
               | _prune
             ] = calls()

      assert log =~ "building"
      assert log =~ image
    end

    @tag subject: "Lagrange.Hosting.FullstackImage.Builder/leaves-present-image-alone"
    test "leaves a present image alone" do
      assert Builder.run(run: recorder(0), mechanisms: @docker, dockerfile?: true) == :present
      assert [["image", "inspect", _]] = calls()
    end

    @tag subject: "Lagrange.Hosting.FullstackImage.Builder/failed-build-is-logged-and"
    test "a failed build is logged and returned, never raised" do
      log =
        capture_log(fn ->
          assert {:error, _} =
                   Builder.run(run: recorder(1, 1), mechanisms: @docker, dockerfile?: true)

          assert {:error, _} =
                   Builder.run(
                     run: fn _, _, _ -> raise ErlangError, original: :enoent end,
                     mechanisms: @docker,
                     dockerfile?: true
                   )
        end)

      assert log =~ "could not build"
    end

    @tag subject: "Lagrange.Hosting.FullstackImage.Builder/boot-child-returns-at-once"
    test "the boot child returns at once while the build is still running" do
      test = self()

      slow = fn "docker", _args, _opts ->
        send(test, {:running, self()})

        receive do
          :finish -> {"", 0}
        end
      end

      assert {:ok, pid} =
               Builder.start_link(run: slow, mechanisms: @docker, dockerfile?: true)

      assert_receive {:running, runner}
      assert Process.alive?(pid)
      send(runner, :finish)
    end
  end

  describe "a node that cannot build" do
    @describetag scenario: "sandbox/FR-109/S5"

    test "runs nothing without a Docker-backed stack" do
      assert Builder.run(
               run: recorder(1),
               mechanisms: %{elixir: ExSandbox.Mechanism.Beam},
               dockerfile?: true
             ) == :skipped

      assert calls() == []
    end

    @tag subject: "Lagrange.Hosting.FullstackImage.Builder/runs-nothing-without-recipe-on"
    test "runs nothing without the recipe on disk, as in a release" do
      assert Builder.run(run: recorder(1), mechanisms: @docker, dockerfile?: false) == :skipped
      assert calls() == []
    end
  end
end

defmodule Gatehouse.BaseRefTest do
  @moduledoc "The one base ref the diff checks compare against (`verification/FR-1003`)."
  # guards: Gatehouse.Base
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.Base

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The `GATEHOUSE_BASE` reading is scoped to each test's process: an async
  # neighbour neither sees it nor sets it, and the variable of the shell that
  # runs the suite reaches no test.
  setup do
    Gatehouse.Config.put_scoped(:base_env, :unset)
  end

  defp config(dir, text), do: put!(dir, ".gatehouse.exs", text)

  describe "ref/1" do
    test "is `main` with no setting", %{tmp_dir: dir} do
      assert Base.ref(dir) == "main"
    end

    test "is the `base:` setting", %{tmp_dir: dir} do
      config(dir, ~s([base: "develop"]))
      assert Base.ref(dir) == "develop"
    end

    test "is the ref a caller named over the setting, and the setting after", %{tmp_dir: dir} do
      config(dir, ~s([base: "develop"]))
      assert Base.with_ref("release", fn -> Base.ref(dir) end) == "release"
      assert Base.with_ref(nil, fn -> Base.ref(dir) end) == "develop"
      assert Base.ref(dir) == "develop"
    end
  end

  describe "resolve/1" do
    @tag scenario: "testing/FR-1214/S1"
    test "the repository setting beats a stale product variable", %{tmp_dir: dir} do
      config(dir, ~s([base: "main"]))

      script = "IO.inspect(Gatehouse.Base.resolve(#{inspect(dir)}))"
      paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

      env = [{"RESHER_BASE_REF", "develop"}, {"GATEHOUSE_BASE", ""}]
      {out, 0} = System.cmd("elixir", paths ++ ["-e", script], env: env, stderr_to_stdout: true)

      assert String.trim(out) == ~s({"main", :config})
      assert Base.resolve(dir) == {"main", :config}
    end

    @tag scenario: "testing/FR-1214/S2"
    test "GATEHOUSE_BASE wins over the setting, the flag wins over both", %{tmp_dir: dir} do
      config(dir, ~s([base: "main"]))
      Gatehouse.Config.put_scoped(:base_env, "release")
      assert Base.resolve(dir) == {"release", :env}
      assert Base.ref(dir) == "release"
      assert Base.with_ref("topic", fn -> Base.resolve(dir) end) == {"topic", :flag}
    end

    test "is main from the default with nothing set", %{tmp_dir: dir} do
      assert Base.resolve(dir) == {"main", :default}
    end

    test "an empty GATEHOUSE_BASE is no override", %{tmp_dir: dir} do
      Gatehouse.Config.put_scoped(:base_env, "")
      assert Base.resolve(dir) == {"main", :default}
    end

    test "labels each source as a person reads it" do
      assert Base.source_label(:flag) == "--base"
      assert Base.source_label(:env) == "GATEHOUSE_BASE"
      assert Base.source_label(:config) == ".gatehouse.exs"
      assert Base.source_label(:default) == "default"
    end
  end

  describe "skip/2" do
    setup %{tmp_dir: dir} do
      repo!(dir, %{"a.txt" => "a\n"})
      git!(dir, ["branch", "develop"])
      :ok
    end

    test "names the base when the branch is the base", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "develop"])
      assert Base.skip(dir, "develop") == "the branch is the base develop"
    end

    test "names the base when a detached HEAD is its commit", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "--detach", "develop"])
      assert Base.skip(dir, "develop") == "HEAD is the base develop"
    end

    test "is nil on a named branch not yet committed to", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "-b", "work"])
      assert Base.skip(dir, "develop") == nil
    end

    test "is nil on a branch with its own commit", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "-b", "work"])
      put!(dir, "a.txt", "b\n")
      commit!(dir, "work")
      assert Base.skip(dir, "develop") == nil
    end
  end

  describe "changes/2" do
    # The repository of `verification/FR-1003/S3`: `develop` is behind `main`
    # and holds the gate config differently; the work branch is cut from it.
    setup %{tmp_dir: dir} do
      repo!(dir, %{".gatehouse.exs" => "[]\n", "lib/a.ex" => "a\n"})
      git!(dir, ["branch", "develop"])
      put!(dir, ".gatehouse.exs", "[base: \"develop\"]\n")
      commit!(dir, "main moves on")
      git!(dir, ["checkout", "-q", "-b", "work", "develop"])
      :ok
    end

    test "lists what the work changed since it left the ref", %{tmp_dir: dir} do
      put!(dir, ".gatehouse.exs", "[base: \"develop\"]\n")
      put!(dir, "lib/new.ex", "new\n")
      File.rm!(Path.join(dir, "lib/a.ex"))

      assert Base.changes(dir, "develop") ==
               {:ok,
                [{:modified, ".gatehouse.exs"}, {:deleted, "lib/a.ex"}, {:added, "lib/new.ex"}]}
    end

    test "leaves out what the ref gained after the work left it", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "main"])
      put!(dir, "lib/later.ex", "later\n")
      commit!(dir, "main gains a file")
      git!(dir, ["checkout", "-q", "work"])
      put!(dir, "lib/new.ex", "new\n")

      assert Base.changes(dir, "main") == {:ok, [{:added, "lib/new.ex"}]}
    end

    test "names a base that is no commit", %{tmp_dir: dir} do
      assert {:error, message} = Base.changes(dir, "nowhere")
      assert message =~ "the base nowhere is no commit HEAD shares"
    end
  end

  describe "changes/2 against a base behind its upstream" do
    setup %{tmp_dir: dir} do
      origin = dir <> "_origin"
      File.rm_rf!(origin)
      File.mkdir_p!(origin)
      git!(origin, ["init", "-q", "--bare", "-b", "main", origin])
      repo!(dir, %{"lib/a.ex" => "a\n"})
      git!(dir, ["remote", "add", "origin", origin])
      git!(dir, ["push", "-q", "-u", "origin", "main"])
      put!(dir, "lib/landed.ex", "landed\n")
      commit!(dir, "landed on origin")
      git!(dir, ["push", "-q", "origin", "main"])
      git!(dir, ["checkout", "-q", "-b", "work", "origin/main"])
      git!(dir, ["branch", "-f", "main", "main~1"])
      {:ok, origin: origin}
    end

    @tag scenario: "verification/FR-1003/S6"
    test "leaves out what landed on the upstream while the ref stayed behind", %{tmp_dir: dir} do
      put!(dir, "lib/new.ex", "new\n")

      assert Base.changes(dir, "main") == {:ok, [{:added, "lib/new.ex"}]}
    end

    test "compares with the ref when the upstream does not contain it", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "main"])
      put!(dir, "lib/local.ex", "local\n")
      commit!(dir, "local only")
      git!(dir, ["checkout", "-q", "-b", "other", "main~1"])
      put!(dir, "lib/new.ex", "new\n")

      assert Base.changes(dir, "main") == {:ok, [{:added, "lib/new.ex"}]}
    end

    @tag scenario: "verification/FR-1003/S7"
    test "leaves out the upstream's commits when the ref diverged from it", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "main"])
      put!(dir, "lib/local.ex", "local\n")
      commit!(dir, "local only")
      git!(dir, ["checkout", "-q", "work"])
      put!(dir, "lib/new.ex", "new\n")

      assert Base.changes(dir, "main") == {:ok, [{:added, "lib/new.ex"}]}
      assert Base.changes(dir, "origin/main") == {:ok, [{:added, "lib/new.ex"}]}
    end

    @tag scenario: "verification/FR-1003/S8"
    test "leaves out the commits of both sides when the branch merged them", %{tmp_dir: dir} do
      git!(dir, ["checkout", "-q", "main"])
      put!(dir, "lib/local.ex", "local\n")
      commit!(dir, "local only")
      git!(dir, ["checkout", "-q", "work"])
      git!(dir, ["merge", "-q", "--no-edit", "main"])
      put!(dir, "lib/new.ex", "new\n")
      refs = git!(dir, ["for-each-ref"])

      assert Base.changes(dir, "main") == {:ok, [{:added, "lib/new.ex"}]}
      assert git!(dir, ["for-each-ref"]) == refs
    end
  end
end

defmodule LagrangeHost.HostPublishedTest do
  @moduledoc """
  After a cutover the deploy requests the published hostnames (`deployment/FR-311`), refuses
  a HEAD its origin's default branch lacks (`deployment/FR-312`), `host.eval` evaluates code
  in the serving release (`deployment/FR-313`) and `host.sites` requests and wakes the
  published sites (`deployment/FR-314`), against stubs of the host and of HTTPS.
  """
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag :tmp_dir

  @inventory """
  all:
    hosts:
      box:
        ansible_host: 10.0.0.1
        ansible_user: max
    children:
      platform:
        hosts:
          box:
  """
  @clean_journal ~s({"_SYSTEMD_UNIT": "demo@a.service", "PRIORITY": "6", "MESSAGE": "started"}\n)
  @starting %{
    status: 503,
    headers: %{"retry-after" => ["5"]},
    body: "<title>Starting…</title>"
  }
  @not_published %{status: 503, headers: %{}, body: "<title>Not published yet</title>"}
  @unavailable %{status: 503, headers: %{}, body: "<title>Unavailable</title>"}

  defp product(root, config \\ %{}) do
    write(root, "ops/host.exs", inspect(Map.merge(%{release: "demo", settle: 0}, config)))
    write(root, "ops/ansible/inventory/hosts.yml", @inventory)
    write(root, "ops/host/deploy.sh", "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(root, "ops/host/deploy.sh"), 0o755)
    {_, 0} = git(root, ["init", "-q", "-b", "main"])
    {_, 0} = git(root, ~w(-c user.email=t@t -c user.name=t commit -q --allow-empty -m x))
    :ok
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp answer(published),
    do:
      JSON.encode!(%{sandboxes: %{failed: 0, stuck: 0}, alerts: [], published: published}) <>
        "\n"

  defp host(published, log \\ nil) do
    fn _exe, [_target, command], _opts ->
      if log, do: Agent.update(log, &(&1 ++ [command]))

      cond do
        command =~ "journalctl" -> {@clean_journal, 0}
        command =~ "host-health.sh published" -> {Enum.join(published, "\n") <> "\n", 0}
        command =~ "host-health.sh" -> {answer(published), 0}
        command =~ "host-eval.sh" -> {"", 0}
        true -> {"ok release demo abc\n", 0}
      end
    end
  end

  # Each URL's answers in turn; the last one repeats.
  defp https(answers) do
    {:ok, agent} = Agent.start_link(fn -> answers end)

    request = fn url ->
      Agent.get_and_update(agent, fn state ->
        case Map.fetch!(state, url) do
          [last] -> {last, state}
          [next | rest] -> {next, Map.put(state, url, rest)}
        end
      end)
    end

    {request, agent}
  end

  defp ok(status \\ 200), do: {:ok, %{status: status, headers: %{}, body: ""}}

  defp deploy(root, published, request, argv \\ [], wait \\ 0) do
    Mix.Task.reenable("host.deploy")

    deps = [
      runner: host(published),
      state: root,
      request: request,
      sleep: fn _ -> :ok end,
      wait: wait
    ]

    File.cd!(root, fn -> Mix.Tasks.Host.Deploy.run(argv, deps) end)
  end

  defp refused(fun), do: with_io(fn -> assert_raise Mix.Error, fun end)

  describe "deployment/FR-311" do
    @tag scenario: "deployment/FR-311/S2"
    test "a published host answering 502 fails the deploy after its cutover, naming it",
         %{tmp_dir: root} do
      product(root)
      {request, _} = https(%{"https://a.example/" => [ok()], "https://b.example/" => [ok(502)]})

      {error, out} = refused(fn -> deploy(root, ["a.example", "b.example"], request) end)

      assert error.mix == 3
      assert out =~ "fail published:b.example answered 502"
      assert out =~ "next: mix host.sites"
      assert out =~ "ok published 1 of 2 requested answered"
    end

    @tag scenario: "deployment/FR-311/S2"
    test "the fault page of a failed sandbox fails at once", %{tmp_dir: root} do
      product(root)
      {request, _} = https(%{"https://a.example/" => [{:ok, @unavailable}]})

      {error, out} = refused(fn -> deploy(root, ["a.example"], request) end)

      assert error.mix == 3
      assert out =~ "fail published:a.example answered the fault page"
    end

    @tag scenario: "deployment/FR-311/S3"
    test "the starting page is waited through and the not-published page passes",
         %{tmp_dir: root} do
      product(root)

      {request, _} =
        https(%{
          "https://a.example/" => [{:ok, @starting}, {:ok, @starting}, ok()],
          "https://b.example/" => [{:ok, @not_published}]
        })

      out =
        capture_io(fn ->
          assert :ok = deploy(root, ["a.example", "b.example"], request, [], 60)
        end)

      assert out =~ "ok published 1 of 2 requested answered, 1 not published yet; 2 published"
    end

    @tag scenario: "deployment/FR-311/S4"
    test "published_sample bounds how many hostnames are requested", %{tmp_dir: root} do
      product(root, %{published_sample: 1})
      hosts = for n <- 1..4, do: "s#{n}.example"
      {:ok, calls} = Agent.start_link(fn -> 0 end)
      request = fn _url -> Agent.update(calls, &(&1 + 1)) && ok() end

      out = capture_io(fn -> assert :ok = deploy(root, hosts, request) end)

      assert Agent.get(calls, & &1) == 1
      assert out =~ "ok published 1 of 1 requested answered, 0 not published yet; 4 published"
    end
  end

  describe "deployment/FR-312" do
    setup %{tmp_dir: root} do
      product(root)
      origin = Path.join(root, "origin.git")
      {_, 0} = git(root, ["clone", "-q", "--bare", root, origin])
      {_, 0} = git(root, ["remote", "add", "origin", origin])
      {_, 0} = git(root, ["fetch", "-q", "origin"])
      {_, 0} = git(root, ~w(-c user.email=t@t -c user.name=t commit -q --allow-empty -m branch))
      :ok
    end

    @tag scenario: "deployment/FR-312/S1"
    test "a HEAD origin/main lacks is refused before any push, naming the fix",
         %{tmp_dir: root} do
      {request, _} = https(%{})

      {error, _out} = refused(fn -> deploy(root, [], request) end)

      assert error.message =~ ~r/HEAD \w{12} is not on origin\/main/
      assert error.message =~ "merge it into main, push and deploy from there"
      assert error.message =~ "--allow-unmerged"
    end

    @tag scenario: "deployment/FR-312/S2"
    test "--allow-unmerged deploys it, and a merged HEAD needs no flag", %{tmp_dir: root} do
      {request, _} = https(%{})

      capture_io(fn -> assert :ok = deploy(root, [], request, ["--allow-unmerged"]) end)

      {_, 0} = git(root, ["push", "-q", "origin", "HEAD:main"])
      capture_io(fn -> assert :ok = deploy(root, [], request) end)
    end
  end

  describe "deployment/FR-313" do
    @tag scenario: "deployment/FR-313/S1"
    test "host.eval sends the file's code to host-eval.sh as the product", %{tmp_dir: root} do
      product(root)
      write(root, "ask.exs", "IO.puts(node())\n")

      out = run(root, Mix.Tasks.Host.Eval, ["ask.exs", "--dry-run"])

      assert out =~
               "sudo -n env LAGRANGE_PRODUCT=demo " <>
                 "/opt/demo/build/deps/lagrange/packages/lagrange_host/priv/bin/host-eval.sh"

      assert out =~ "IO.puts(node())"
    end

    @tag scenario: "deployment/FR-313/S2"
    test "an evaluation that fails exits 1 and one that succeeds names the file",
         %{tmp_dir: root} do
      product(root)
      write(root, "ask.exs", "1\n")
      answer = fn status -> fn _exe, _args, _opts -> {"", status} end end

      out = run(root, Mix.Tasks.Host.Eval, ["ask.exs"], runner: answer.(0))
      assert out =~ "ok eval ask.exs"

      Mix.Task.reenable("host.eval")

      assert_raise Mix.Error, ~r/the expression exited 1/, fn ->
        run(root, Mix.Tasks.Host.Eval, ["-e", "raise :x"], runner: answer.(1))
      end
    end
  end

  describe "deployment/FR-314" do
    @tag scenario: "deployment/FR-314/S1"
    test "host.sites reports each published host's answer", %{tmp_dir: root} do
      product(root)
      {request, _} = https(%{"https://a.example/" => [ok()], "https://b.example/" => [ok(502)]})
      deps = [runner: host(["a.example", "b.example"]), request: request, wait: 0]

      Mix.Task.reenable("host.sites")

      {error, out} =
        refused(fn -> File.cd!(root, fn -> Mix.Tasks.Host.Sites.run([], deps) end) end)

      assert out =~ "ok published:a.example answered 200"
      assert out =~ "fail published:b.example answered 502"
      assert error.message =~ "next: mix host.sites --wake"
    end

    @tag scenario: "deployment/FR-314/S2"
    test "--wake asks the release to start a batch's failed sandboxes before requesting it",
         %{tmp_dir: root} do
      product(root)
      hosts = for n <- 1..4, do: "w#{n}.example"
      {request, _} = https(Map.new(hosts, &{"https://#{&1}/", [ok()]}))
      {:ok, log} = Agent.start_link(fn -> [] end)
      deps = [runner: host(hosts, log), request: request, wait: 0]

      run(root, Mix.Tasks.Host.Sites, ["--wake", "--batch", "3"], deps)

      wakes = log |> Agent.get(& &1) |> Enum.filter(&(&1 =~ "host-eval.sh"))
      assert length(wakes) == 2
      assert hd(wakes) =~ ~s(["w1.example", "w2.example", "w3.example"])
    end

    @tag subject: "Mix.Tasks.Host.Sites.wake_expression/1"
    test "the wake expression is Elixir that calls modules a package defines" do
      expression = Mix.Tasks.Host.Sites.wake_expression(["a.example"])
      assert {:ok, _} = Code.string_to_quoted(expression)

      defined =
        for file <- Path.wildcard(Path.expand("../../*/lib/**/*.ex", __DIR__)),
            [_, module] <- Regex.scan(~r/^\s*defmodule ([\w.]+) do/m, File.read!(file)),
            into: MapSet.new(),
            do: module

      called =
        for [_, module] <- Regex.scan(~r/\b(Lagrange(?:\.[A-Z]\w*)+)\.[a-z_]+[!?]?\(/, expression),
            uniq: true,
            do: module

      assert Enum.reject(called, &(&1 in defined)) == []
    end
  end

  defp run(root, task, argv, deps \\ []) do
    Mix.Task.reenable(Mix.Task.task_name(task))
    capture_io(fn -> File.cd!(root, fn -> task.run(argv, deps) end) end)
  end
end

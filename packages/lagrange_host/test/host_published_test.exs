defmodule LagrangeHost.HostPublishedTest do
  @moduledoc """
  After a cutover the deploy requests the published hostnames (`deployment/FR-311`), refuses
  a HEAD its deploy remote's default branch lacks (`deployment/FR-312`), `host.eval` evaluates code
  in the serving release (`deployment/FR-313`) and `host.sites` requests and wakes the
  published sites (`deployment/FR-314`), against stubs of the host and of HTTPS.
  """
  # Sync: cwd -- the host tasks read the product from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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
    {_, 0} = commit(root, "x")
    :ok
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)

  defp commit(root, message),
    do: git(root, ~w(-c user.email=t@t -c user.name=t commit -q --allow-empty -m) ++ [message])

  defp write(root, path, body) do
    path = Path.join(root, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp answer(published),
    do:
      JSON.encode!(%{sandboxes: %{failed: 0, stuck: 0}, alerts: [], published: published}) <>
        "\n"

  # The host: `published` is what the release lists; `log` records each command run, with
  # what a wake sent on its stdin; `wake` is the exit status of the evaluation.
  defp host(published, log \\ nil, wake \\ 0) do
    fn _exe, [_target, command], opts ->
      if log, do: Agent.update(log, &(&1 ++ [{:host, command, opts[:stdin]}]))

      cond do
        command =~ "journalctl" -> {@clean_journal, 0}
        command =~ "host-health.sh published" -> {Enum.join(published || [], "\n") <> "\n", 0}
        command =~ "host-health.sh" -> {answer(published), 0}
        command =~ "host-eval.sh" -> {"", wake}
        true -> {"ok release demo abc\n", 0}
      end
    end
  end

  # Each URL's answers in turn; the last one repeats. `log` records each request.
  defp https(answers, log \\ nil) do
    {:ok, agent} = Agent.start_link(fn -> answers end)

    fn url ->
      if log, do: Agent.update(log, &(&1 ++ [{:request, url}]))

      Agent.get_and_update(agent, fn state ->
        case Map.fetch!(state, url) do
          [last] -> {last, state}
          [next | rest] -> {next, Map.put(state, url, rest)}
        end
      end)
    end
  end

  defp counted(answer) do
    {:ok, calls} = Agent.start_link(fn -> 0 end)
    {fn _url -> Agent.update(calls, &(&1 + 1)) && answer end, calls}
  end

  # A clock that only `sleep` moves.
  defp clock do
    {:ok, time} = Agent.start_link(fn -> 0 end)
    [now: fn -> Agent.get(time, & &1) end, sleep: &Agent.update(time, fn t -> t + &1 end)]
  end

  defp ok(status \\ 200), do: {:ok, %{status: status, headers: %{}, body: ""}}

  defp deploy(root, published, request, argv \\ [], deps \\ []) do
    Mix.Task.reenable("host.deploy")

    deps =
      Keyword.merge(
        [runner: host(published), state: root, request: request, sleep: fn _ -> :ok end, wait: 0],
        deps
      )

    File.cd!(root, fn -> Mix.Tasks.Host.Deploy.run(argv, deps) end)
  end

  defp sites(root, argv, deps) do
    Mix.Task.reenable("host.sites")
    File.cd!(root, fn -> Mix.Tasks.Host.Sites.run(argv, deps) end)
  end

  defp refused(fun), do: with_io(fn -> assert_raise Mix.Error, fun end)

  describe "deployment/FR-311" do
    @tag scenario: "deployment/FR-311/S2"
    test "a published host answering 502 fails the deploy after its cutover, naming it",
         %{tmp_dir: root} do
      product(root)
      request = https(%{"https://a.example/" => [ok()], "https://b.example/" => [ok(502)]})

      {error, out} = refused(fn -> deploy(root, ["a.example", "b.example"], request) end)

      assert error.mix == 3
      assert out =~ "fail published:b.example answered 502"
      assert out =~ "next: mix host.sites"
      assert out =~ "ok published 1 of 2 requested answered 2xx; 2 published"
      assert out =~ "deploy at most once more before mix host.rollback"
    end

    @tag scenario: "deployment/FR-311/S2"
    test "the fault page, a 3xx and a 4xx fail at once, with one request each",
         %{tmp_dir: root} do
      product(root)

      for {answer, detail} <- [
            {{:ok, @unavailable}, "answered the fault page"},
            {ok(301), "answered 301"},
            {ok(404), "answered 404"}
          ] do
        {request, calls} = counted(answer)

        {error, out} =
          refused(fn -> deploy(root, ["a.example"], request, [], [wait: 60] ++ clock()) end)

        assert error.mix == 3
        assert out =~ "fail published:a.example #{detail}"
        assert Agent.get(calls, & &1) == 1
      end
    end

    @tag scenario: "deployment/FR-311/S2"
    test "a redirect on the same host is followed and retried through the wait; another host fails",
         %{tmp_dir: root} do
      product(root)
      redirect = fn to -> {:ok, %{status: 307, headers: %{"location" => [to]}, body: ""}} end

      request =
        https(%{
          "https://a.example/" => [redirect.("/home"), ok()],
          "https://a.example/home" => [redirect.("http://a.example/")],
          "http://a.example/" => [ok()]
        })

      out = capture_io(fn -> deploy(root, ["a.example"], request) end)
      refute out =~ "fail published"

      {request, calls} = counted(redirect.("/"))

      {error, out} =
        refused(fn -> deploy(root, ["a.example"], request, [], [wait: 60] ++ clock()) end)

      assert error.mix == 3
      assert out =~ "fail published:a.example no answer: redirected more than 3 times"
      assert Agent.get(calls, & &1) == 48

      {request, calls} = counted(redirect.("https://elsewhere.example/"))

      {error, out} =
        refused(fn -> deploy(root, ["a.example"], request, [], [wait: 60] ++ clock()) end)

      assert error.mix == 3
      assert out =~ "fail published:a.example answered 307"
      assert Agent.get(calls, & &1) == 1
    end

    @tag scenario: "deployment/FR-311/S2"
    test "another 5xx and a missing answer are retried until the wait ends, then fail",
         %{tmp_dir: root} do
      product(root)

      for {answer, detail} <- [
            {ok(502), "answered 502"},
            {{:error, "timeout"}, "no answer: timeout"}
          ] do
        {request, calls} = counted(answer)

        {error, out} =
          refused(fn -> deploy(root, ["a.example"], request, [], [wait: 60] ++ clock()) end)

        assert error.mix == 3
        assert out =~ "fail published:a.example #{detail}"
        assert Agent.get(calls, & &1) == 12
      end
    end

    @tag scenario: "deployment/FR-311/S2"
    test "a probe that raises fails the published item after the cutover, exiting 3",
         %{tmp_dir: root} do
      product(root)

      {error, out} =
        refused(fn -> deploy(root, ["a.example"], fn _url -> raise "resolver crashed" end) end)

      assert error.mix == 3
      assert out =~ "fail published:a.example no answer: resolver crashed"
      assert out =~ "warn redeploy deploy at most once more before mix host.rollback"
    end

    @tag scenario: "deployment/FR-311/S3"
    test "the starting page is waited through and the not-published page warns, naming the host",
         %{tmp_dir: root} do
      product(root)

      request =
        https(%{
          "https://a.example/" => [{:ok, @starting}, {:ok, @starting}, ok()],
          "https://b.example/" => [{:ok, @not_published}]
        })

      out =
        capture_io(fn ->
          assert :ok =
                   deploy(root, ["a.example", "b.example"], request, [], [wait: 60] ++ clock())
        end)

      assert out =~ "warn published:b.example answered the not-published page"
      assert out =~ "ok published 1 of 2 requested answered 2xx; 2 published"
    end

    @tag scenario: "deployment/FR-311/S3"
    test "the starting page is known by its title when it carries no Retry-After",
         %{tmp_dir: root} do
      product(root)
      bare = %{@starting | headers: %{}}
      request = https(%{"https://a.example/" => [{:ok, bare}, ok()]})

      out =
        capture_io(fn ->
          assert :ok = deploy(root, ["a.example"], request, [], [wait: 60] ++ clock())
        end)

      assert out =~ "ok published 1 of 1 requested answered 2xx"
    end

    @tag scenario: "deployment/FR-311/S4"
    test "published_sample bounds how many hostnames are requested", %{tmp_dir: root} do
      product(root, %{published_sample: 1})
      hosts = for n <- 1..4, do: "s#{n}.example"
      {request, calls} = counted(ok())

      out = capture_io(fn -> assert :ok = deploy(root, hosts, request) end)

      assert Agent.get(calls, & &1) == 1
      assert out =~ "ok published 1 of 1 requested answered 2xx; 4 published"
    end

    @tag scenario: "deployment/FR-311/S4"
    test "a published_sample other than :all or a positive count is refused", %{tmp_dir: root} do
      for sample <- [0, "3"] do
        product(root, %{published_sample: sample})

        assert_raise ArgumentError,
                     ~r/published_sample is #{Regex.escape(inspect(sample))}/,
                     fn ->
                       LagrangeHost.load(root)
                     end
      end
    end

    @tag scenario: "deployment/FR-311/S2"
    test "a release without the hosting extension is not requested", %{tmp_dir: root} do
      product(root)
      {request, calls} = counted(ok())

      out = capture_io(fn -> assert :ok = deploy(root, nil, request) end)

      assert Agent.get(calls, & &1) == 0
      refute out =~ "published"
    end

    @tag subject: "LagrangeHost.Published.pages/0"
    test "the pages it tells apart are the ones the platform's cold start serves" do
      cold_start =
        File.read!(
          Path.expand("../../lagrange_hosting/lib/lagrange/hosting/web/cold_start.ex", __DIR__)
        )

      pages = LagrangeHost.Published.pages()

      for {page, title} <- [
            starting: "Starting…",
            not_published: "Not published yet",
            unavailable: "Unavailable"
          ] do
        assert pages[page] == "<title>#{title}</title>"
        assert cold_start =~ ~r/page\((dgettext\("cold_start", )?"#{Regex.escape(title)}"/
      end

      assert cold_start =~ "<title>\#{title}</title>"
      assert cold_start =~ ~s{put_resp_header("retry-after"}
    end
  end

  describe "deployment/FR-312" do
    setup %{tmp_dir: root} do
      product(root)
      origin = Path.join(root, "origin.git")
      {_, 0} = git(root, ["clone", "-q", "--bare", root, origin])
      {_, 0} = git(root, ["remote", "add", "origin", origin])
      {_, 0} = git(root, ["fetch", "-q", "origin"])
      {_, 0} = commit(root, "branch")
      {:ok, origin: origin}
    end

    @tag scenario: "deployment/FR-312/S1"
    test "a HEAD origin/main lacks is refused before any push, naming the fix",
         %{tmp_dir: root} do
      {error, _out} = refused(fn -> deploy(root, [], https(%{})) end)

      assert error.message =~ ~r/HEAD \w{12} is not on origin\/main/
      assert error.message =~ "merge it into main, push and deploy from there"
      assert error.message =~ "--allow-unmerged"
    end

    @tag scenario: "deployment/FR-312/S2"
    test "--allow-unmerged deploys it, and a merged HEAD needs no flag, detached or not",
         %{tmp_dir: root} do
      request = https(%{})

      capture_io(fn -> assert :ok = deploy(root, [], request, ["--allow-unmerged"]) end)

      {_, 0} = git(root, ["push", "-q", "origin", "HEAD:main"])
      capture_io(fn -> assert :ok = deploy(root, [], request) end)

      {_, 0} = git(root, ["checkout", "-q", "--detach"])
      capture_io(fn -> assert :ok = deploy(root, [], request) end)
    end

    @tag scenario: "deployment/FR-312/S1"
    test "the default branch is the one origin's HEAD names when origin/HEAD is unset",
         %{tmp_dir: root, origin: origin} do
      git(root, ["remote", "set-head", "origin", "-d"])
      {_, 0} = git(root, ["push", "-q", "origin", "HEAD:trunk"])
      {_, 0} = git(origin, ["--git-dir=.", "symbolic-ref", "HEAD", "refs/heads/trunk"])
      {_, 0} = commit(root, "ahead of trunk")

      {error, _out} = refused(fn -> deploy(root, [], https(%{})) end)

      assert error.message =~ ~r/is not on origin\/trunk/
    end

    @tag scenario: "deployment/FR-312/S1"
    test "an unknown default branch or a failed fetch refuses, naming why",
         %{tmp_dir: root, origin: origin} do
      git(root, ["remote", "set-head", "origin", "-d"])
      {_, 0} = git(origin, ["--git-dir=.", "symbolic-ref", "HEAD", "refs/heads/none"])
      {error, _out} = refused(fn -> deploy(root, [], https(%{})) end)
      assert error.message =~ "origin's default branch is unknown: origin names no HEAD branch"

      {_, 0} = git(root, ["symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main"])
      File.rename!(origin, origin <> ".gone")
      {error, _out} = refused(fn -> deploy(root, [], https(%{})) end)
      assert error.message =~ "fetching origin/main failed:"
    end

    @tag scenario: "deployment/FR-312/S2"
    test "a checkout without origin, and a dry run, are not checked", %{tmp_dir: root} do
      out = capture_io(fn -> assert :ok = deploy(root, [], https(%{}), ["--dry-run"]) end)
      assert out =~ "dry run"

      {_, 0} = git(root, ["remote", "remove", "origin"])
      capture_io(fn -> assert :ok = deploy(root, [], https(%{})) end)
    end

    @tag scenario: "deployment/FR-312/S3"
    test "deploy_remote names the remote whose default branch is checked", %{tmp_dir: root} do
      ci = Path.join(root, "ci.git")
      {_, 0} = git(root, ["clone", "-q", "--bare", root, ci])
      {_, 0} = git(root, ["remote", "add", "ci", ci])
      config = %{release: "demo", settle: 0}

      write(root, "ops/host.exs", inspect(Map.put(config, :deploy_remote, "ci")))
      capture_io(fn -> assert :ok = deploy(root, [], https(%{})) end)

      write(root, "ops/host.exs", inspect(config))
      {error, _out} = refused(fn -> deploy(root, [], https(%{})) end)
      assert error.message =~ ~r/HEAD \w{12} is not on origin\/main/
    end

    @tag scenario: "deployment/FR-312/S3"
    test "a deploy_remote other than a remote name is refused", %{tmp_dir: root} do
      for remote <- ["", :ci] do
        write(root, "ops/host.exs", inspect(%{release: "demo", deploy_remote: remote}))

        assert_raise ArgumentError, ~r/deploy_remote is #{Regex.escape(inspect(remote))}/, fn ->
          LagrangeHost.load(root)
        end
      end
    end
  end

  describe "deployment/FR-313" do
    @tag scenario: "deployment/FR-313/S1"
    test "host.eval runs host-eval.sh as the product and sends the code on stdin, not argv",
         %{tmp_dir: root} do
      product(root)
      write(root, "ask.exs", "IO.puts(node())\n")

      out = run(root, Mix.Tasks.Host.Eval, ["ask.exs", "--dry-run"])

      assert out =~
               "sudo -n env LAGRANGE_PRODUCT=demo " <>
                 "/opt/demo/build/deps/lagrange/packages/lagrange_host/priv/bin/host-eval.sh"

      refute out =~ "IO.puts(node())"

      {:ok, log} = Agent.start_link(fn -> [] end)
      run(root, Mix.Tasks.Host.Eval, ["ask.exs"], runner: host([], log))

      assert [{:host, command, "IO.puts(node())\n"}] = Agent.get(log, & &1)
      assert command =~ ~r/host-eval\.sh\z/
    end

    @tag scenario: "deployment/FR-313/S1"
    test "the code reaches the local command's stdin, past any per-argument limit",
         %{tmp_dir: dir} do
      code = String.duplicate("x", 200_000)

      assert {^code, 0} = LagrangeHost.Remote.cmd("cat", [], stdin: code, into: "", cd: dir)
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
      request = https(%{"https://a.example/" => [ok()], "https://b.example/" => [ok(502)]})
      deps = [runner: host(["a.example", "b.example"]), request: request, wait: 0]

      {error, out} = refused(fn -> sites(root, [], deps) end)

      assert out =~ "ok published:a.example answered 200"
      assert out =~ "fail published:b.example answered 502"
      assert error.message =~ "next: mix host.sites --wake"
    end

    @tag scenario: "deployment/FR-314/S1"
    test "a listed line that is no hostname warns, and an empty listing requests nothing",
         %{tmp_dir: root} do
      product(root)
      {request, calls} = counted(ok())
      deps = [runner: host(["a.example", "Warning: noise"]), request: request, wait: 0]

      out = capture_io(fn -> assert :ok = sites(root, [], deps) end)
      assert out =~ "warn listing not a hostname: Warning: noise"
      assert Agent.get(calls, & &1) == 1

      out =
        capture_io(fn -> assert :ok = sites(root, [], Keyword.put(deps, :runner, host(nil))) end)

      assert out =~ "ok published 0 of 0 requested answered 2xx; 0 published"
      assert Agent.get(calls, & &1) == 1
    end

    @tag scenario: "deployment/FR-314/S1"
    test "--batch outside 1 to 4 is refused", %{tmp_dir: root} do
      product(root)

      for batch <- ["0", "5"] do
        assert_raise Mix.Error, ~r/--batch is #{batch}; pass 1 to 4/, fn ->
          sites(root, ["--batch", batch], runner: host([]))
        end
      end
    end

    @tag scenario: "deployment/FR-314/S2"
    test "--wake asks the release to start each batch's failed sandboxes before requesting it",
         %{tmp_dir: root} do
      product(root)
      hosts = for n <- 1..4, do: "w#{n}.example"
      {:ok, log} = Agent.start_link(fn -> [] end)
      request = https(Map.new(hosts, &{"https://#{&1}/", [ok()]}), log)
      deps = [runner: host(hosts, log), request: request, wait: 0]

      capture_io(fn -> assert :ok = sites(root, ["--wake", "--batch", "3"], deps) end)

      [:listing | events] = log |> Agent.get(& &1) |> Enum.map(&summarize/1)

      wakes = for {:wake, hosts} <- events, do: hosts
      assert wakes == [~w(w1.example w2.example w3.example), ~w(w4.example)]

      for host <- hosts do
        woken = Enum.find_index(events, &(elem(&1, 0) == :wake and host in elem(&1, 1)))
        requested = Enum.find_index(events, &(&1 == {:request, host}))
        assert woken < requested, "#{host} was requested before its wake: #{inspect(events)}"
      end
    end

    @tag scenario: "deployment/FR-314/S2"
    test "the wake is Elixir that calls modules a package defines, and its failure is reported",
         %{tmp_dir: root} do
      product(root)
      {:ok, log} = Agent.start_link(fn -> [] end)

      deps = [
        runner: host(["a.example"], log, 1),
        request: https(%{"https://a.example/" => [ok()]}),
        wait: 0
      ]

      {error, out} = refused(fn -> sites(root, ["--wake"], deps) end)

      assert out =~ "fail wake waking a.example exited 1"
      assert error.message =~ "waking a.example exited 1"

      [expression] =
        for {:host, command, stdin} <- Agent.get(log, & &1), command =~ "host-eval.sh", do: stdin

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

      assert called != []
      assert Enum.reject(called, &(&1 in defined)) == []
    end
  end

  defp summarize({:host, command, stdin}) do
    cond do
      command =~ "host-health.sh published" ->
        :listing

      command =~ "host-eval.sh" ->
        {:wake, Regex.scan(~r/"([\w.]+\.example)"/, stdin) |> Enum.map(&List.last/1)}
    end
  end

  defp summarize({:request, "https://" <> rest}), do: {:request, String.trim_trailing(rest, "/")}

  defp run(root, task, argv, deps \\ []) do
    Mix.Task.reenable(Mix.Task.task_name(task))
    capture_io(fn -> File.cd!(root, fn -> task.run(argv, deps) end) end)
  end
end

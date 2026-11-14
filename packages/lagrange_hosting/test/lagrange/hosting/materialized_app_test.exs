defmodule Lagrange.Hosting.MaterializedAppTest do
  @moduledoc """
  Reading the build state out of the application's own output.

  ## Why the fixtures are transcripts

  Every log in this file was **captured** from a materialized application in
  the fullstack image, not written to fit the classifier: one booting, one
  recompiling a template successfully, one failing to compile that template,
  and one that failed and was then fixed. The last is the case a naive reading
  gets wrong -- the failure is still in the log after the fix, so "does the log
  contain a compile error" answers `:failing` forever.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.MaterializedApp

  @boot """
  20:59:10.051 [info] Polling file changes every 500ms...
  20:59:10.075 [info] Running StorefrontWeb.Endpoint with Bandit 1.12.5 at 0.0.0.0:4000 (http)
  20:59:10.075 [info] Access StorefrontWeb.Endpoint at http://localhost:4000
  20:59:10.204 [info] GET /
  20:59:10.229 [info] Sent 200 in 25ms
  """

  @failure """
  == Compilation error in file lib/storefront_web/components/design.ex ==
  ** (Phoenix.LiveView.TagEngine.Tokenizer.ParseError) lib/storefront_web/components/design/site_header.html.heex:1:17: unmatched closing tag. Expected </h1> for <h1> at line 1, got: </h2>
    |
  1 | <header><h1>Shop</h2></header>
    |                 ^
      (phoenix_live_view 1.2.11) lib/phoenix_live_view/tag_engine/parser.ex:68: Phoenix.LiveView.TagEngine.Parser.parse!/2
  """

  @recompile """
  20:41:29.254 [debug] Live reload: lib/storefront_web/components/design/site_header.html.heex
  Compiling 1 file (.ex)
  20:41:29.430 [info] Sent 200 in 1ms
  """

  @refailure """
  Compiling 1 file (.ex)

  ** (Phoenix.LiveView.TagEngine.Tokenizer.ParseError) lib/storefront_web/components/design/home/site_header.html.heex:1:57: unmatched closing tag. Expected </h1> for <h1> at line 1, got: </h2>
    |
  1 | <header data-component="SiteHeader" class="top"><h1>Shop</h2></header>
    |                                                         ^
      (phoenix_live_view 1.2.12) lib/phoenix_live_view/tag_engine/parser.ex:68: Phoenix.LiveView.TagEngine.Parser.parse!/2
  """

  @runtime_error """
  05:25:53.287 [info] Sent 500 in 11ms
  05:25:53.289 [debug] Converted error :undef to 500 response
  05:25:53.293 [error] ** (UndefinedFunctionError) function StorefrontWeb.Components.Design.site_header_home/1 is undefined (module StorefrontWeb.Components.Design is not available)
  """

  @boot_error """
  Generated storefront app
  05:25:53.586 [error] Running StorefrontWeb.Endpoint with Bandit 1.13.1 at http failed, port 4000 already in use
  ** (Mix) Could not start application storefront: Storefront.Application.start(:normal, []) returned an error: shutdown: failed to start child: StorefrontWeb.Endpoint
      ** (EXIT) :eaddrinuse
  """

  describe "the last marker is the state (8.6)" do
    @tag subject: "Lagrange.Hosting.MaterializedApp/booted-server-has-served-page-building"
    test "a booted server that has served a page is building" do
      assert MaterializedApp.classify(@boot) == :ok
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/compile-error-failing"
    test "a compile error is failing" do
      assert MaterializedApp.classify(@boot <> @failure) == :failing
    end

    @tag subject:
           "Lagrange.Hosting.MaterializedApp/successful-recompile-after-failure-building-again"
    test "a successful recompile after a failure is building again" do
      assert MaterializedApp.classify(@boot <> @failure <> @recompile) == :ok
    end

    @tag subject:
           "Lagrange.Hosting.MaterializedApp/failure-after-successful-recompile-failing-again"
    test "a failure after a successful recompile is failing again" do
      assert MaterializedApp.classify(@boot <> @recompile <> @failure) == :failing
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/recompile-of-failed-file-still-failing"
    test "a second compile of a file that still fails is failing" do
      assert MaterializedApp.classify(@boot <> @failure <> @refailure) == :failing
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/boot-error-after-compile-not-compile-failure"
    test "a server that compiled and then could not start is not a compile failure" do
      assert MaterializedApp.classify(@boot <> @recompile <> @boot_error) == :ok
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/runtime-error-in-page-not-compile-failure"
    test "a runtime error raised in a page is not a compile failure" do
      assert MaterializedApp.classify(@boot <> @recompile <> @runtime_error) == :ok
    end
  end

  describe "nothing read is not the same as nothing wrong (8.6)" do
    @tag subject: "Lagrange.Hosting.MaterializedApp/empty-log-unknown-never-ok"
    test "an empty log is unknown, never ok" do
      assert MaterializedApp.classify("") == :unknown
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/output-compile-any-kind-unknown"
    test "output with no compile of any kind in it is unknown" do
      assert MaterializedApp.classify("20:59:10.204 [info] GET /\n") == :unknown
    end
  end

  describe "the log the platform reads is the log it writes (8.6)" do
    @tag subject: "Lagrange.Hosting.MaterializedApp/path-so-start-read-cannot-disagree"
    test "one path, so a start and a read cannot disagree" do
      assert log_in(MaterializedApp.log_path(), "/home/sandbox") == "/tmp/lagrange-app.log"
    end

    # A Beam sandbox's mount view has no `/tmp`. The expression is evaluated by
    # a real `sh` with the first candidate pointed at a directory that does not
    # exist, which is that sandbox as the script sees it.
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/sandbox-tmp-writes-log-home"
    test "a sandbox with no /tmp writes the log into HOME", %{tmp_dir: home} do
      no_tmp = String.replace(MaterializedApp.log_path(), "/tmp", "/nonexistent-tmp")

      assert log_in(no_tmp, home) == Path.join(home, "lagrange-app.log")
    end
  end

  describe "the application has a writable temporary directory" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/sandbox-tmp-gives-tmpdir-in-home"
    test "a sandbox with no /tmp exports TMPDIR under HOME and creates it", %{tmp_dir: home} do
      no_tmp = String.replace(MaterializedApp.tmpdir(), "/tmp", "/nonexistent-tmp")

      {out, 0} =
        System.cmd("sh", ["-c", ~s(#{no_tmp}\necho "$TMPDIR")],
          env: [{"HOME", home}, {"TMPDIR", nil}]
        )

      assert String.trim(out) == Path.join(home, ".tmp")
      assert File.dir?(Path.join(home, ".tmp"))
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/both-scripts-set-tmpdir"
    test "both start scripts set it before mix runs" do
      for script <- [MaterializedApp.start_script(), MaterializedApp.slot_script("a", 4001)] do
        {at, _} = :binary.match(script, MaterializedApp.tmpdir())
        {mix, _} = :binary.match(script, "deps.get")
        assert at < mix
      end
    end
  end

  @lock """
  %{
    "decimal": {:hex, :decimal, "2.3.0", "3ad6255aa77b4a3c4f818171b12d237500e63525c2fd056699967a3e7ea20f62", [:mix], [], "hexpm", "a4d66355cb29cb47c3cf30e71329e58361cfcb37c34235ef3bf1d7bf3773aeac"},
    "jason": {:hex, :jason, "1.4.4", "b9226785a9aa77b6857ca22832cffa5d5011a667207eb2a0ad56adb5db443b8a", [:mix], [{:decimal, "~> 1.0 or ~> 2.0", [hex: :decimal, repo: "hexpm", optional: true]}], "hexpm", "c5eb0cab91f094599f94d55bc63409236a8ec69a21a67814529e8d5f6cc90b3b"},
    "telemetry": {:hex, :telemetry, "1.3.0", "fedebbae410d715cf8e7062c96a1ef32ec22e764197f70cda73d82778d61e7a2", [:rebar3], [], "hexpm", "7015fc8919dbe63764f4b4b87a95b7c0996bd539e0d499be6ec9d7f3875b79e6"},
    "plug": {:hex, :plug, "1.18.1", "5067f26f7745b7e31bc3368bc1a2b818b9779faa959b49c934c17730efc911cf", [:mix], [], "hexpm", "57a57db70df2b422b564437d2d33cf8d33cd16339c1edb190cd11b1a3a546cc2"}
  }
  """

  @mix_exs """
  defmodule Storefront.MixProject do
    use Mix.Project

    def project do
      [
        app: :storefront,
        version: "0.1.0"
      ]
    end
  end
  """

  @cold_deps """
  Resolving Hex dependencies...
  * Getting decimal (Hex package)
  ==> decimal
  Compiling 4 files (.ex)
  Generated decimal app
  ==> telemetry
  ===> Analyzing applications...
  ===> Compiling telemetry
  """

  @cold_app """
  ==> jason
  Compiling 10 files (.ex)
  Generated jason app
  ==> plug
  Compiling 52 files (.ex)
  Generated plug app
  ==> storefront
  Compiling 42 files (.ex)
  """

  @cold_started "Generated storefront app\n"

  describe "how far a cold build has come" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/dependencies-built-count-against-locked-ones"
    test "the dependencies built count against the locked ones", %{tmp_dir: dir} do
      assert %{phase: :deps, done: 2, total: 4, fraction: fraction} =
               read_in(dir, @cold_deps)

      assert_in_delta fraction, 0.4, 0.001
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/application-s-compile-names-files"
    test "the application's own compile names its files", %{tmp_dir: dir} do
      assert %{phase: :app, done: 4, total: 4, files: 42, fraction: fraction} =
               read_in(dir, @cold_deps <> @cold_app)

      assert fraction > 0.8
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/generated-application-starting"
    test "a generated application is starting", %{tmp_dir: dir} do
      assert %{phase: :starting} = read_in(dir, @cold_deps <> @cold_app <> @cold_started)
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/bar-advances-every-step-log"
    test "the bar advances with every step of the log", %{tmp_dir: dir} do
      steps = [@cold_deps, @cold_app, @cold_started]

      fractions =
        for n <- 1..length(steps),
            do: read_in(dir, steps |> Enum.take(n) |> Enum.join()).fraction

      assert fractions == Enum.sort(fractions)
      assert length(Enum.uniq(fractions)) == length(steps)
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/booted-endpoint-ends-live-reload-after"
    test "a booted endpoint ends it, a live reload after it included", %{tmp_dir: dir} do
      log = @cold_deps <> @cold_app <> @cold_started <> @boot <> @recompile
      assert read_in(dir, log) == nil
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/compile-error-ends"
    test "a compile error ends it", %{tmp_dir: dir} do
      assert read_in(dir, @cold_deps <> @failure) == nil
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/dependency-header-older-than-tail-still"
    test "a dependency header older than the tail still counts", %{tmp_dir: dir} do
      noise = Enum.map_join(1..300, fn n -> "warning: line #{n}\n" end)

      assert %{phase: :deps, done: 2} = read_in(dir, @cold_deps <> noise)
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/lock-count-against-total-unknown"
    test "with no lock to count against, the total is unknown" do
      assert %{phase: :deps, done: 2, total: nil, fraction: nil} =
               MaterializedApp.progress(@cold_deps)
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/warm-start-compiles-only-application"
    test "a warm start compiles only the application" do
      assert %{phase: :app, files: 3} = MaterializedApp.progress("Compiling 3 files (.ex)\n")
    end

    @tag subject: "Lagrange.Hosting.MaterializedApp/log-compile-has-nothing-show"
    test "a log with no compile in it has nothing to show" do
      assert MaterializedApp.progress("") == nil
      assert MaterializedApp.progress(@boot) == nil
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag subject: "Lagrange.Hosting.MaterializedApp/same-read-still-classifies-build"
    test "the same read still classifies the build", %{tmp_dir: dir} do
      assert classify_in(dir, @cold_deps <> @failure) == :failing
    end
  end

  defp read_in(dir, log), do: dir |> output_in(log) |> MaterializedApp.progress()

  defp classify_in(dir, log), do: dir |> output_in(log) |> MaterializedApp.classify()

  defp output_in(dir, log) do
    File.write!(Path.join(dir, "mix.lock"), @lock)
    File.write!(Path.join(dir, "mix.exs"), @mix_exs)
    File.write!(Path.join(dir, "lagrange-app.log"), log)

    script =
      :root
      |> MaterializedApp.reading_script()
      |> String.replace("/tmp", "/nonexistent-tmp")
      |> String.replace("/workspace", ~s("#{dir}"))

    {output, 0} = System.cmd("sh", ["-c", script], env: [{"HOME", dir}])
    output
  end

  defp log_in(expression, home) do
    {path, 0} = System.cmd("sh", ["-c", "echo #{expression}"], env: [{"HOME", home}])
    String.trim(path)
  end
end

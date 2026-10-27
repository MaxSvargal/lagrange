defmodule Axonn.Promoted.TestTheProductThroughTheKit.PlatformReachTest do
  @moduledoc """
  Promoted out of the archived change test-the-product-through-the-kit.

  `testing/FR-075`: a product test reaches package runtime only through the
  kit. Each scenario writes a package and a product test into a tree of its
  own and reads the `platform_mechanics` source rule over it.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)
  @rule "platform_mechanics"

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    put(dir, "packages/lagrange_platform/lib/lagrange/metering/writer.ex", """
    defmodule Lagrange.Metering.Writer do
      use Oban.Worker, queue: :meter_write
      def perform(_job), do: :ok
    end
    """)

    put(dir, "packages/lagrange_engine/lib/lagrange/engine/stage_worker.ex", """
    defmodule Lagrange.Engine.StageWorker do
      use Oban.Worker, queue: :stages
      def perform(_job), do: :ok
    end
    """)

    put(dir, "apps/a/lib/a/mail_worker.ex", """
    defmodule A.MailWorker do
      use Oban.Worker, queue: :mail
      def perform(_job), do: :ok
    end
    """)

    put(dir, "apps/a/test.ceiling", "platform_mechanics 0\n")
    %{rules: source_rules()}
  end

  describe "a new reach into a package's queue" do
    @describetag scenario: "testing/FR-075/S1"

    test "is reported naming the file, line, queue, package and kit call", %{
      tmp_dir: dir,
      rules: rules
    } do
      rel = "apps/a/test/meter_test.exs"

      put(dir, rel, """
      defmodule A.MeterTest do
        use ExUnit.Case, async: true

        test "meters" do
          Oban.drain_queue(queue: :meter_write)
        end
      end
      """)

      assert [%{file: ^rel, line: 5, message: message}] = rules.findings(dir, @rule)
      assert message =~ ":meter_write"
      assert message =~ "lagrange_platform"
      assert message =~ "Lagrange.Platform.Test.settle/1"

      assert [%{file: "apps/a/test.ceiling", message: over}] =
               rules.findings(dir, @rule <> "_ceiling")

      assert over =~ "#{@rule} 1 > 0"
    end
  end

  describe "the product's own worker" do
    @describetag scenario: "testing/FR-075/S2"

    test "is not a reach", %{tmp_dir: dir, rules: rules} do
      put(dir, "apps/a/test/mail_test.exs", """
      defmodule A.MailTest do
        use ExUnit.Case, async: true
        use Oban.Testing, repo: A.Repo

        test "mails" do
          assert :ok = perform_job(A.MailWorker, %{})
          assert_enqueued(worker: A.MailWorker, queue: :mail)
          Oban.drain_queue(queue: :mail)
        end
      end
      """)

      assert rules.findings(dir, @rule) == []
      assert rules.findings(dir, @rule <> "_ceiling") == []
    end
  end

  describe "a call through the kits" do
    @describetag scenario: "testing/FR-075/S3"

    test "is not a reach", %{tmp_dir: dir, rules: rules} do
      put(dir, "apps/a/test/settle_test.exs", """
      defmodule A.SettleTest do
        use ExUnit.Case, async: true

        test "settles", %{run: run, scope: scope} do
          Lagrange.Engine.Test.settle(run, scope)
          Lagrange.Platform.Test.settle(deadline_ms: 1_000)
        end
      end
      """)

      assert rules.findings(dir, @rule) == []
      assert rules.findings(dir, @rule <> "_ceiling") == []
    end
  end

  defp source_rules do
    rules = Ops.Gates.SourceRules
    apply(rules, :load, [])
    rules
  end

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end

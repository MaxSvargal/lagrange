defmodule Gatehouse.ApiEventsTest do
  @moduledoc """
  `platform/FR-099/S1` -- a removed event fails the gate, named.
  `platform/FR-099/S2` -- a renamed product-facing task fails the gate, named.
  """
  # protects: platform/FR-099
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface.Api

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end

  defp telemetry(events) do
    """
    defmodule Pkg.Telemetry do
      @moduledoc "Events."
      @moduledoc tier: :public
      @prefix [:pkg, :run]

      def events do
        stops = for kind <- [:stop], do: @prefix ++ [kind]
        stops ++ #{inspect(events)}
      end
    end

    defmodule Pkg.Internal do
      @moduledoc "Hidden."
      def events, do: [[:pkg, :hidden]]
    end

    defmodule Pkg.Computed do
      @moduledoc "Computed."
      @moduledoc tier: :public
      def events, do: File.ls!(".")
    end
    """
  end

  defp task(name) do
    """
    defmodule Mix.Tasks.Pkg.#{name} do
      @moduledoc "Does it."
      @moduledoc tier: :public
      @shortdoc "Does it"
      use Mix.Task
      @impl Mix.Task
      def run(_argv), do: :ok
    end

    defmodule Mix.Tasks.Pkg.Quiet do
      @moduledoc "Not a product's."
      @shortdoc "Internal"
      use Mix.Task
      @impl Mix.Task
      def run(_argv), do: :ok
    end
    """
  end

  defp snapshot!(root), do: write(root, "api.snapshot", Api.render(root))

  @tag scenario: "platform/FR-099/S1"
  test "a package that stops declaring an event fails, naming it", %{tmp_dir: root} do
    write(root, "lib/pkg/telemetry.ex", telemetry([[:pkg, :run, :start]]))
    snapshot!(root)
    previous = Api.rows(root)

    assert "event [:pkg, :run, :stop]" in previous
    assert "event [:pkg, :run, :start]" in previous
    assert [_, _] = Enum.filter(previous, &String.starts_with?(&1, "event "))

    write(root, "lib/pkg/telemetry.ex", telemetry([]))
    snapshot!(root)

    assert [unnamed, _abrupt] = Api.problems(root, previous)
    assert unnamed =~ "event [:pkg, :run, :start]"
    assert unnamed =~ "### Breaking"
  end

  @tag scenario: "platform/FR-099/S2"
  test "a product-facing task renamed fails, naming it", %{tmp_dir: root} do
    write(root, "lib/mix/tasks/pkg.go.ex", task("Go"))
    snapshot!(root)
    previous = Api.rows(root)

    assert "task pkg.go" in previous
    refute "task pkg.quiet" in previous

    write(root, "lib/mix/tasks/pkg.go.ex", task("Run"))
    snapshot!(root)

    problems = Api.problems(root, previous)
    assert Enum.any?(problems, &(&1 =~ "drops `task pkg.go`; name `pkg.go` under `### Breaking`"))

    write(root, "CHANGELOG.md", "## 0.2.0\n\n### Breaking\n\n- `pkg.go` is now `pkg.run`.\n")
    refute Enum.any?(Api.problems(root, previous), &(&1 =~ "name `pkg.go`"))
  end
end

defmodule Gatehouse.PackageSurfaceCallersTest do
  @moduledoc "`testing/FR-1256`, `testing/FR-1257`: the compiler's call data reads Ash builder calls, MFA tuples and a graph of functions."
  use ExUnit.Case, async: true

  alias Gatehouse.PackageSurface.Callers

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp read(tmp, files) do
    package = Path.join(tmp, "pkg")

    paths =
      for {rel, body} <- files do
        path = Path.join(package, rel)
        File.mkdir_p!(Path.dirname(path))
        File.write!(path, body)
        path
      end

    ebin = Path.join(tmp, "ebin")
    File.mkdir_p!(ebin)
    Code.put_compiler_option(:debug_info, true)

    {:ok, _modules, _diagnostics} =
      Kernel.ParallelCompiler.compile_to_path(paths, ebin, return_diagnostics: true)

    Callers.read(%{package => ebin})
  end

  @tag subject: "testing/FR-1256/S1/a-builder-names-an-action"
  test "a literal builder action counts for its resource and a variable one is ambiguous",
       %{tmp_dir: tmp} do
    data =
      read(tmp, [
        {"lib/publish.ex",
         """
         defmodule Fr1256A.Publish do
           def go(params), do: Ash.Changeset.for_create(Fr1256A.Post, :publish, params)

           def chained,
             do: Fr1256A.Post |> Ash.Changeset.new() |> Ash.Changeset.for_create(:archive)
         end
         """},
        {"lib/any.ex",
         """
         defmodule Fr1256A.Any do
           def go(action, params), do: Ash.Changeset.for_create(Fr1256A.Post, action, params)
         end
         """}
      ])

    assert data.actions[{Fr1256A.Post, :publish}] == MapSet.new([{Fr1256A.Publish, :go, 1}])
    assert data.actions[{Fr1256A.Post, :archive}] == MapSet.new([{Fr1256A.Publish, :chained, 0}])
    assert data.ambiguous == [{{Fr1256A.Any, :go, 2}, nil}]
    refute Enum.any?(data.actions, fn {_, callers} -> {Fr1256A.Any, :go, 2} in callers end)
    assert Fr1256A.Publish in data.calls[{Ash.Changeset, :for_create, 3}]
  end

  @tag subject: "testing/FR-1256/S1/a-builder-names-an-action"
  test "a literal action on a resource the call does not name is ambiguous", %{tmp_dir: tmp} do
    data =
      read(tmp, [
        {"lib/unknown.ex",
         """
         defmodule Fr1256E.Unknown do
           def go(resource, params), do: Ash.Changeset.for_create(resource, :publish, params)
         end
         """}
      ])

    assert data.ambiguous == [{{Fr1256E.Unknown, :go, 2}, :publish}]
    assert data.actions == %{}
  end

  @tag subject: "testing/FR-1256/S2/a-permission-check-runs-nothing"
  test "nothing inside `Ash.can?` or `Ash.can` counts", %{tmp_dir: tmp} do
    data =
      read(tmp, [
        {"lib/post.ex",
         """
         defmodule Fr1256B.Post do
           def publish(input), do: input
         end
         """},
        {"lib/check.ex",
         """
         defmodule Fr1256B.Check do
           def pair(actor), do: Ash.can?({Fr1256B.Post, :publish}, actor)
           def triple(actor), do: Ash.can?({Fr1256B.Post, :publish, %{}}, actor)

           def built(actor),
             do: Ash.can(Ash.Changeset.for_create(Fr1256B.Post, :publish, %{}), actor)
         end
         """}
      ])

    assert data.actions[{Fr1256B.Post, :publish}] == nil
    assert data.ambiguous == []
    assert data.calls[{Fr1256B.Post, :publish, 1}] == nil
    assert Fr1256B.Check in data.calls[{Ash, :can?, 2}]
  end

  @tag subject: "testing/FR-1256/S3/a-tuple-reference-counts"
  test "a tuple of a scanned module reaches its arities from the argument count",
       %{tmp_dir: tmp} do
    data =
      read(tmp, [
        {"lib/worker.ex",
         """
         defmodule Fr1256C.Worker do
           def run, do: :none
           def run(a, b), do: {a, b}
           def done, do: :done
         end
         """},
        {"lib/holder.ex",
         """
         defmodule Fr1256C.Holder do
           def job, do: {Fr1256C.Worker, :run, [1]}
           def any(args), do: {Fr1256C.Worker, :done, args}
         end
         """},
        {"lib/plain.ex",
         """
         defmodule Fr1256C.Plain do
           def result, do: {:ok, :done, []}
         end
         """}
      ])

    assert Fr1256C.Holder in data.calls[{Fr1256C.Worker, :run, 2}]
    assert data.calls[{Fr1256C.Worker, :run, 0}] == nil
    assert Fr1256C.Holder in data.calls[{Fr1256C.Worker, :done, 0}]
    assert Enum.filter(data.calls, fn {_, callers} -> Fr1256C.Plain in callers end) == []
  end

  @tag subject: "testing/FR-1257/S1/an-edge-names-the-calling-function-and-line"
  test "an edge runs from the calling function to the callee with its line", %{tmp_dir: tmp} do
    data =
      read(tmp, [
        {"lib/b.ex",
         """
         defmodule Fr1257A.B do
           def g(x, y), do: {x, y}
         end
         """},
        {"lib/a.ex",
         String.duplicate("\n", 9) <>
           """
           defmodule Fr1257A.A do
             def f(x),
               do: Fr1257A.B.g(x, x)
           end
           """}
      ])

    edge = {{Fr1257A.A, :f, 1}, {Fr1257A.B, :g, 2}}
    assert {Fr1257A.B, :g, 2} in data.graph.edges[{Fr1257A.A, :f, 1}]
    assert data.graph.lines[edge] == [12]
    assert {Fr1257A.A, :f, 1} in data.graph.nodes
    assert {Fr1257A.B, :g, 2} in data.graph.nodes
    assert data.calls[{Fr1257A.B, :g, 2}] == MapSet.new([Fr1257A.A])
  end

  @tag subject: "testing/FR-1257/S2/a-local-call-is-an-edge"
  test "a call to a private function of the same module is an edge", %{tmp_dir: tmp} do
    data =
      read(tmp, [
        {"lib/a.ex",
         """
         defmodule Fr1257B.A do
           def f(x), do: {x, h()}
           defp h, do: :h
         end
         """}
      ])

    assert data.graph.edges[{Fr1257B.A, :f, 1}] == MapSet.new([{Fr1257B.A, :h, 0}])
    assert {Fr1257B.A, :h, 0} in data.graph.nodes
  end
end

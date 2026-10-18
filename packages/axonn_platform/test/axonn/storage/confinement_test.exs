defmodule Axonn.Storage.ConfinementTest do
  @moduledoc """
  The containment rule extracted out of `Axonn.Design.Materializer.Workspace`.

  ## Why the writer's rule is a property and not a table

  A table of escapes is a list of the escapes somebody thought of. The ones that
  matter are the ones nobody wrote down -- a `..` that climbs out and back in, a
  root that is itself relative, a path whose expansion is a *prefix* of the root
  rather than a child of it (`/srv/work` against root `/srv/workspace`). The
  property states the rule instead of sampling it: accepted exactly when the
  expansion is a strict descendant.

  ## Fault injection

  mutant: `check/2` returns `{:ok, path}` instead of `Path.safe_relative/2` -> red on the two symlink refusals only.

  Expansion is the boundary and refuses the climbs on its own; `safe_relative/2`
  adds the links, which expansion cannot see because it is string arithmetic.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a path is in a workspace only when it expands strictly beneath it
  use ExUnitProperties

  alias Axonn.Storage.Confinement

  # A vocabulary wide enough to build every shape that matters: ordinary names,
  # both dot segments, and the empty segment that produces a `//`.
  defp segment do
    one_of([
      constant(".."),
      constant("."),
      constant(""),
      string(?a..?z, min_length: 1, max_length: 3)
    ])
  end

  defp relative_path do
    gen all(segments <- list_of(segment(), min_length: 1, max_length: 4)) do
      Enum.join(segments, "/")
    end
  end

  defp path do
    one_of([relative_path(), map(relative_path(), &("/" <> &1))])
  end

  defp root do
    gen all(
          segments <-
            list_of(string(?a..?z, min_length: 1, max_length: 4), min_length: 1, max_length: 3)
        ) do
      "/" <> Enum.join(segments, "/")
    end
  end

  describe "check_all/2 -- the writer's rule" do
    @tag subject: "Axonn.Storage.Confinement/accepts-path-exactly-expansion-strict"
    property "accepts a path exactly when its expansion is a strict descendant of the expanded root" do
      check all(root <- root(), paths <- list_of(path(), max_length: 5)) do
        expanded_root = Path.expand(root)

        expected =
          Enum.reject(paths, fn p ->
            String.starts_with?(Path.expand(p, expanded_root), expanded_root <> "/")
          end)

        case Confinement.check_all(root, paths) do
          :ok -> assert expected == []
          {:error, {:path_escapes_workspace, refused}} -> assert refused == Enum.sort(expected)
        end
      end
    end

    @tag subject: "Axonn.Storage.Confinement/refuses-whole-set-one-path"
    property "refuses the whole set when any one path escapes" do
      check all(root <- root(), inside <- list_of(relative_path(), max_length: 3)) do
        escape = "../" <> Path.basename(root) <> "-elsewhere/leak"

        assert {:error, {:path_escapes_workspace, [^escape]}} =
                 Confinement.check_all(root, Enum.filter(inside, &inside?(root, &1)) ++ [escape])
      end
    end

    @tag subject: "Axonn.Storage.Confinement/root-inside-itself"
    test "the root is not inside itself" do
      assert {:error, {:path_escapes_workspace, ["", "."]}} =
               Confinement.check_all("/srv/ws", ["", "."])
    end

    @tag subject: "Axonn.Storage.Confinement/sibling-name-merely-starts-root"
    test "a sibling whose name merely starts with the root's is outside it" do
      assert {:error, {:path_escapes_workspace, ["/srv/workspace-old/app.ex"]}} =
               Confinement.check_all("/srv/workspace", ["/srv/workspace-old/app.ex"])
    end

    @tag subject: "Axonn.Storage.Confinement/absolute-path-inside-root-accepted"
    test "an absolute path inside the root is accepted, as it was before the move" do
      assert :ok = Confinement.check_all("/srv/ws", ["/srv/ws/lib/app.ex"])
    end

    @tag subject: "Axonn.Storage.Confinement/escaping-paths-come-back-sorted"
    test "escaping paths come back sorted, so a refusal reads the same twice" do
      assert {:error, {:path_escapes_workspace, ["../a", "../b", "../c"]}} =
               Confinement.check_all("/srv/ws", ["../c", "../a", "../b"])
    end
  end

  describe "check/2 -- the reader's rule" do
    setup do
      root = Path.join(System.tmp_dir!(), "confinement-#{System.unique_integer([:positive])}")
      File.mkdir_p!(Path.join(root, "lib"))
      File.write!(Path.join(root, "lib/app.ex"), "defmodule App do end\n")
      on_exit(fn -> File.rm_rf!(root) end)
      %{root: root}
    end

    @tag subject: "Axonn.Storage.Confinement/resolves-path-inside-root-expansion"
    test "resolves a path inside the root to its expansion", %{root: root} do
      assert {:ok, resolved} = Confinement.check(root, "lib/app.ex")
      assert resolved == Path.join(Path.expand(root), "lib/app.ex")
    end

    @tag subject: "Axonn.Storage.Confinement/refuses-climb-naming-path-given"
    test "refuses a climb out, naming the path as it was given", %{root: root} do
      assert {:error, {:path_escapes_workspace, ["../../etc/passwd"]}} =
               Confinement.check(root, "../../etc/passwd")
    end

    @tag subject: "Axonn.Storage.Confinement/refuses-absolute-path-reader-never"
    test "refuses an absolute path, which a reader never has cause to send", %{root: root} do
      assert {:error, {:path_escapes_workspace, ["/etc/passwd"]}} =
               Confinement.check(root, "/etc/passwd")
    end

    @tag subject: "Axonn.Storage.Confinement/refuses-root-itself-because-caller"
    test "refuses the root itself, because every caller is about to open a file", %{root: root} do
      assert {:error, {:path_escapes_workspace, ["."]}} = Confinement.check(root, ".")
      assert {:error, {:path_escapes_workspace, [""]}} = Confinement.check(root, "")
    end

    @tag subject: "Axonn.Storage.Confinement/refuses-symlink-pointing-above-root"
    test "refuses a symlink pointing above the root rather than following it", %{root: root} do
      File.ln_s!("/etc", Path.join(root, "escape"))

      assert {:error, {:path_escapes_workspace, ["escape/passwd"]}} =
               Confinement.check(root, "escape/passwd")
    end

    @tag subject: "Axonn.Storage.Confinement/accepts-symlink-stays-inside-root"
    test "accepts a symlink that stays inside the root", %{root: root} do
      File.ln_s!("lib", Path.join(root, "source"))

      assert {:ok, resolved} = Confinement.check(root, "source/app.ex")
      assert File.read!(resolved) == "defmodule App do end\n"
    end

    # The refusal errs inward: `Path.safe_relative/2` refuses an absolute
    # component wherever it appears, including a link target that lands back
    # inside the root. Materialization writes no symlinks, so the cost is a
    # file the code view declines to open -- never a file outside the
    # workspace that it opens.
    @tag subject: "Axonn.Storage.Confinement/refuses-inside-root-symlink-target"
    test "refuses an inside-the-root symlink whose target is written absolutely", %{root: root} do
      File.ln_s!(Path.join(root, "lib"), Path.join(root, "absolute-source"))

      assert {:error, {:path_escapes_workspace, ["absolute-source/app.ex"]}} =
               Confinement.check(root, "absolute-source/app.ex")
    end
  end

  defp inside?(root, path) do
    expanded_root = Path.expand(root)
    String.starts_with?(Path.expand(path, expanded_root), expanded_root <> "/")
  end
end

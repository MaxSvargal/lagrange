defmodule Gatehouse.Clone do
  @moduledoc """
  A tree copy that shares blocks where the file system takes a clone, and the
  probe that says when it cannot (`coding-loop/FR-10237`, `coding-loop/FR-10238`).
  `copy/3` asks `cp` for a clone first (`-c` on macOS, `--reflink=auto` on
  Linux) and falls back to a plain copy; it never fails over the clone.
  `full_copy/2` probes a root once per BEAM with `cp --reflink=always` (`-c`
  on macOS) on a scratch file there.
  """
  @moduledoc tier: :public

  alias Gatehouse.Executable

  @doc """
  Copies `from` to `to` with `cp -p -R` and `opts[:flags]`, a clone where
  `to`'s file system takes one; `opts[:cp]` is the `cp` to run. A partial target
  of a failed clone is removed before the plain copy. Returns the last
  `{output, status}` of `cp`.
  """
  @spec copy(Path.t(), Path.t(), keyword()) :: {String.t(), non_neg_integer()}
  def copy(from, to, opts \\ []) do
    cp = opts[:cp] || Executable.command("cp")
    plain = ["-p", "-R" | opts[:flags] || []] ++ [from, to]

    case clone_flag() do
      nil ->
        System.cmd(cp, plain, stderr_to_stdout: true)

      flag ->
        with {_, status} when status != 0 <-
               System.cmd(cp, [flag | plain], stderr_to_stdout: true) do
          File.rm_rf(to)
          System.cmd(cp, plain, stderr_to_stdout: true)
        end
    end
  end

  @doc """
  `nil` when a copy under `root` clones, or cannot be told; otherwise the
  finding `"copies are full copies on FSTYPE (ROOT)"`; `opts[:cp]` is the `cp`
  to run.
  """
  @spec full_copy(Path.t(), keyword()) :: String.t() | nil
  def full_copy(root, opts \\ []) do
    cp = opts[:cp] || Executable.command("cp")
    key = {__MODULE__, Path.expand(root), cp}

    case :persistent_term.get(key, :unprobed) do
      :unprobed ->
        result = probe(Path.expand(root), cp)
        :persistent_term.put(key, result)
        result

      result ->
        result
    end
  end

  defp clone_flag do
    case :os.type() do
      {:unix, :darwin} -> "-c"
      {:unix, :linux} -> "--reflink=auto"
      _ -> nil
    end
  end

  defp probe(root, cp) do
    flag = if match?({:unix, :darwin}, :os.type()), do: "-c", else: "--reflink=always"
    file = Path.join(root, ".gatehouse-clone-probe-#{System.unique_integer([:positive])}")

    try do
      with :ok <- File.write(file, "probe\n"),
           {_, status} when status != 0 <-
             System.cmd(cp, [flag, file, file <> ".clone"], stderr_to_stdout: true) do
        "copies are full copies on #{fstype(root)} (#{root})"
      else
        {:error, _} -> nil
        {_, 0} -> nil
      end
    after
      File.rm(file)
      File.rm_rf(file <> ".clone")
    end
  end

  defp fstype(root) do
    with path when is_binary(path) <- Executable.find("findmnt"),
         {out, 0} <- System.cmd(path, ["-no", "FSTYPE", "-T", root], stderr_to_stdout: true),
         type when type != "" <- String.trim(out) do
      type
    else
      _ -> "a file system without reflink"
    end
  end
end

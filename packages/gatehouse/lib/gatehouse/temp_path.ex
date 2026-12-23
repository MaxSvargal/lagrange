defmodule Gatehouse.TempPath do
  @moduledoc """
  Names temporary files so that no other process or account of the host holds
  the same name: the OS pid and a random number, as `System.unique_integer/1`
  starts again in each VM.
  """
  @moduledoc tier: :public

  @doc "Calls `fun` with a new path under the temporary directory and removes what it left there."
  @spec with_path(String.t(), String.t(), (Path.t() -> result)) :: result when result: term()
  def with_path(prefix, suffix \\ "", fun) do
    path = path(prefix, suffix)

    try do
      fun.(path)
    after
      File.rm_rf(path)
    end
  end

  @doc "A new path under the temporary directory, for a file that outlives the call."
  @spec path(String.t(), String.t()) :: Path.t()
  def path(prefix, suffix \\ ""),
    do: Path.join(System.tmp_dir!(), "#{prefix}-#{unique()}#{suffix}")

  @doc "The unique part, `<os pid>-<random number>`, for a name beside a shared file."
  @spec unique() :: String.t()
  def unique, do: "#{System.pid()}-#{:binary.decode_unsigned(:crypto.strong_rand_bytes(6))}"
end

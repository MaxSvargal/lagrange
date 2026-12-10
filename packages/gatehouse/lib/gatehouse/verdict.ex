defmodule Gatehouse.Verdict do
  @moduledoc """
  A prepush verdict published by tree (`testing/FR-2078`): a JSON blob with
  `tree`, `commit`, `seat`, `gatehouse` (its version), `status` (`ok` or
  `failed`) and `steps`, each step's `name`, `status` and `passed`, pushed to
  a remote as `refs/verdicts/prepush/<tree>`. Keyed by tree, so a commit
  made later on the same tree finds it.
  """
  @moduledoc tier: :public

  @type t :: %{String.t() => term()}

  @doc "The ref a verdict on `tree` lives under."
  @spec ref(String.t()) :: String.t()
  def ref(tree), do: "refs/verdicts/prepush/" <> tree

  @doc """
  The verdict of `results` (`Gatehouse.Result`) on `tree`; `passed?:` judges
  each result, `commit:` and `seat:` name the run.
  """
  @spec build([Gatehouse.Result.t()], String.t(), keyword()) :: t()
  def build(results, tree, opts) do
    steps =
      for result <- results do
        %{
          "name" => result.step.name,
          "status" => Atom.to_string(result.status),
          "passed" => Keyword.fetch!(opts, :passed?).(result)
        }
      end

    %{
      "tree" => tree,
      "commit" => opts[:commit],
      "seat" => opts[:seat] || seat(),
      "gatehouse" => version(),
      "status" => if(Enum.all?(steps, & &1["passed"]), do: "ok", else: "failed"),
      "steps" => steps
    }
  end

  @doc "Pushes `verdict` to `remote` under `ref/1` of its tree; `:ok` or `{:error, text}`."
  @spec publish(Path.t(), String.t(), t()) :: :ok | {:error, String.t()}
  def publish(root, remote, %{"tree" => tree} = verdict) do
    file = Path.join(System.tmp_dir!(), "verdict-#{System.unique_integer([:positive])}.json")
    File.write!(file, JSON.encode!(verdict))

    try do
      with {:ok, blob} <- git(root, ["hash-object", "-w", file]),
           {:ok, _} <- git(root, ["push", "-q", remote, "+#{blob}:#{ref(tree)}"]),
           do: :ok
    after
      File.rm(file)
    end
  end

  @doc """
  The verdict `remote` holds for `tree`, fetched into the same ref of the
  checkout at `root`; nil when it holds none or cannot be read.
  """
  @spec lookup(String.t(), String.t(), Path.t()) :: t() | nil
  def lookup(remote, tree, root \\ Gatehouse.Config.root()) do
    ref = ref(tree)

    with {:ok, _} <- git(root, ["fetch", "-q", "--no-tags", remote, "+#{ref}:#{ref}"]),
         {:ok, text} <- git(root, ["cat-file", "blob", ref]),
         {:ok, %{"tree" => ^tree} = verdict} <- JSON.decode(text) do
      verdict
    else
      _ -> nil
    end
  end

  @doc "The steps of `verdict` that did not pass."
  @spec failed(t()) :: [String.t()]
  def failed(verdict), do: for(%{"passed" => false, "name" => n} <- verdict["steps"], do: n)

  defp seat do
    case Gatehouse.Config.env("GATEHOUSE_SEAT") do
      seat when is_binary(seat) and seat != "" -> seat
      _unset -> :inet.gethostname() |> elem(1) |> to_string()
    end
  end

  defp version, do: to_string(Application.spec(:gatehouse, :vsn) || "unknown")

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, String.trim(out)}
    end
  end
end

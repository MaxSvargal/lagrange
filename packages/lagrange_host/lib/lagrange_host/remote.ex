defmodule LagrangeHost.Remote do
  @moduledoc """
  Runs one command on the platform host over ssh, as the `host.*` tasks do
  (`deployment/FR-079`). The host comes from the inventory (`LagrangeHost.Inventory`).
  """

  @doc "The ssh invocation that runs `argv` on `target`, each word quoted for the remote shell."
  @spec ssh(String.t(), [String.t()]) :: {String.t(), [String.t()]}
  def ssh(target, argv), do: {"ssh", [target, Enum.map_join(argv, " ", &shell_word/1)]}

  @doc """
  Runs `argv` on the inventory host `name` (or the only one), streaming its output, and
  returns the remote exit status or the inventory's refusal. `:into` replaces the stream;
  `:stdin` is sent to the command's standard input, never its arguments; `:runner` replaces
  `System.cmd/3` and receives `:stdin` among its options.
  """
  @spec run(LagrangeHost.config(), Path.t(), String.t() | nil, [String.t()], keyword()) ::
          {:ok, non_neg_integer()} | {:error, String.t()}
  def run(config, root, name, argv, opts \\ []) do
    with {:ok, _output, status} <- read(config, root, name, argv, opts), do: {:ok, status}
  end

  @doc false
  @spec read(LagrangeHost.config(), Path.t(), String.t() | nil, [String.t()], keyword()) ::
          {:ok, term(), non_neg_integer()} | {:error, String.t()}
  def read(config, root, name, argv, opts \\ []) do
    with {:ok, host} <- LagrangeHost.Inventory.resolve(config, root, name) do
      {exe, args} = ssh(host.ssh, argv)
      runner = Keyword.get(opts, :runner, &cmd/3)
      into = Keyword.get(opts, :into, IO.stream())

      {output, status} =
        runner.(exe, args, [into: into, stderr_to_stdout: true] ++ Keyword.take(opts, [:stdin]))

      {:ok, output, status}
    end
  end

  @doc false
  @spec cmd(String.t(), [String.t()], keyword()) :: {term(), non_neg_integer()}
  def cmd(exe, args, opts) do
    case Keyword.pop(opts, :stdin) do
      {nil, opts} ->
        System.cmd(exe, args, opts)

      {input, opts} ->
        path =
          Path.join(
            System.tmp_dir!(),
            "lagrange-stdin-#{System.pid()}-#{:rand.uniform(1_000_000_000)}"
          )

        File.write!(path, "", [:exclusive])
        File.chmod!(path, 0o600)

        try do
          File.write!(path, input)
          redirect = ~s(f="$1"; shift; exec "$@" < "$f")
          System.cmd("sh", ["-c", redirect, "sh", path, exe | args], opts)
        after
          File.rm(path)
        end
    end
  end

  @doc false
  @spec shell_word(String.t()) :: String.t()
  def shell_word(word) do
    if Regex.match?(~r/\A[A-Za-z0-9_.\/@:=+,-]+\z/, word),
      do: word,
      else: "'" <> String.replace(word, "'", "'\\''") <> "'"
  end
end

import Config

if config_env() not in [:test, :prod] do
  [module] =
    Code.compile_file(Path.expand("../../lib/lagrange/dotenv.ex", __DIR__))
    |> Enum.map(&elem(&1, 0))

  module.load()
  :code.purge(module)
  :code.delete(module)
  :code.purge(module)
end

Application.put_env(:axonn_ai, :req_options, plug: AxonnAi.Fake)
ExUnit.start()

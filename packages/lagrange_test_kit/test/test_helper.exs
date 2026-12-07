{:ok, _started} =
  Supervisor.start_link(
    [
      KitTest.Endpoint,
      {LagrangeTestKit.Shares, resources: [kit_port: 1, kit_machine: {:machine, 1}]}
    ],
    strategy: :one_for_one
  )

LagrangeTestKit.start()

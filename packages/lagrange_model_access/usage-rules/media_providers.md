# Media providers

- A provider implements `LagrangeMedia.Provider`. It serves a subset of
  `LagrangeMedia.Provider.modalities/0`.
- `LagrangeMedia.Providers.OpenAI` transcribes one clip at once;
  `LagrangeMedia.Providers.OpenAI.media_types/0` lists the recorded types it
  accepts.
- Tests drive `LagrangeMedia.Providers.Fake`:
  - `LagrangeMedia.Providers.Fake.complete/2` finishes a job;
  - `LagrangeMedia.Providers.Fake.fail/3` fails one, optionally with a charge
    that `LagrangeMedia.Providers.Fake.charged/1` reads back;
  - `LagrangeMedia.Providers.Fake.time_out/1` times one out;
  - `LagrangeMedia.Providers.Fake.webhook/2` gives the signed webhook that
    reports a job's status.

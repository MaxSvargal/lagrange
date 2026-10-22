# AxonnMedia

Media generation providers behind one behaviour, with no Axonn dependency:

- `AxonnMedia.Provider`: the behaviour every provider implements, for
  image, video, speech, avatar and transcription jobs, and the operations
  each provider declares per modality.
- `AxonnMedia.Cost`: a provider's own unit and count, priced by the caller.
- `AxonnMedia.Providers.Gemini`: Google's Gemini image generation, which
  answers `submit` with the result.
- `AxonnMedia.Providers.Fake`: completes, fails or times out a job on
  command.

A provider takes its credential and its HTTP options in `opts` and reads no
application environment.

## License

MIT. See `LICENSE`.

## ADDED Requirements

### Requirement: `model-access/FR-055` — a media result its caller keeps is still metered

A media request whose caller keeps the result, storing no asset, SHALL be
recorded as a job and metered from the provider's reported cost exactly as
a stored result is, except where the caller meters the call itself
(`metering/FR-027`).

#### Scenario: a kept transcription is metered with no asset {#model-access/FR-055/S1}
- **WHEN** a transcription is requested with its result kept by the caller
- **THEN** the job completes with no asset, and one consumption record carries the provider's reported audio seconds and their priced cost

#### Scenario: an image call is not metered twice {#model-access/FR-055/S2}
- **WHEN** the image calls of `model-access/FR-036` keep their own result and metering
- **THEN** each is metered once, as before

### Requirement: `model-access/FR-056` — OpenAI transcribes speech at once, as text

The OpenAI provider SHALL serve the transcription modality's `transcribe`
operation synchronously, answering `submit` with the text. It SHALL send
the audio in the format and media type it was recorded in, and SHALL accept
at least WebM, Ogg, MP4, M4A and WAV audio. It SHALL use the model its
options name, `gpt-4o-mini-transcribe` by default, and SHALL pass a request's
hint as the model's prompt. It SHALL report its cost as the seconds of audio
sent, and SHALL return no word timings. An invalid credential, an audio file
over the provider's size limit, a rate limit and an unreachable provider
SHALL each be a distinct outcome.

#### Scenario: a recorded clip comes back as text {#model-access/FR-056/S1}
- **WHEN** a 12-second `audio/webm` clip is submitted with the recorded response for it
- **THEN** `submit` answers done with its text, `words: []`, and a reported cost of 12 audio seconds

#### Scenario: Safari's recording is sent as it is {#model-access/FR-056/S2}
- **WHEN** an `audio/mp4` clip is submitted
- **THEN** the request carries it unconverted, with media type `audio/mp4`

#### Scenario: each failure is its own outcome {#model-access/FR-056/S3}
- **WHEN** the provider answers 401, 413 and 429, and when it cannot be reached
- **THEN** each reaches the caller as a different outcome

## MODIFIED Requirements

### Requirement: `model-access/FR-046` — one gateway routes every media modality, and a modality without a credential is absent

Every media request SHALL go through one gateway. The gateway SHALL take
the modality (image, video, speech, avatar or transcription, which is
speech to text and returns the text, with word timings where the
provider reports them), the operation (`generate`,
`remove_background` or `transcribe`), the tenant and the request, and
route it to the provider the tenant's profile names for that modality.
The image calls of `model-access/FR-036` SHALL go through it, with their
outcomes unchanged.

A modality with no configured credential SHALL be absent:

- its tools are offered to no agent;
- every control that would use it says the modality is not configured on
  this deployment;
- a run completes without it, where its flow allows.

A missing credential, a refusal, a safety block and an unreachable provider
SHALL each reach the caller as a sentence it can act on.

#### Scenario: an unconfigured modality is not offered {#model-access/FR-046/S1}
- **WHEN** video has no credential and image does
- **THEN** a run's tools list `generate_image` and not `generate_video`, and the shell's video control says video is not configured

#### Scenario: images keep their behaviour through the gateway {#model-access/FR-046/S2}
- **WHEN** the image calls of `model-access/FR-036` run through the gateway
- **THEN** each of FR-036's scenarios gives the same outcome as before

#### Scenario: a request names its operation {#model-access/FR-046/S3}
- **WHEN** a request for the image operation `remove_background` goes to a provider that declares only `generate`, and a request for `transcribe` goes to a configured transcription provider
- **THEN** the first is refused before it is sent, and the second returns its text, with word timings when the provider reports them

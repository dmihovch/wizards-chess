# Dialogue and voice

Dialogue accepts a verified chess event and returns a short in-character caption, an optional spoken clip, or both. Providers run outside move validation and persistence. The current server has no paid provider calls.

## Dialogue pipeline

1. On explicit preview, validate the candidate against the current revision and legal moves. On captures, check, or result events, use the committed event and choose one or two relevant speakers.
2. Select a dialogue intent in Go from the event, the speaker’s authored traits, match state, and trust tier. Intent examples include `warn_about_capture`, `volunteer_sacrifice`, `propose_alternative`, `boast`, and `concede`.
3. Build the draft input from typed chess facts, the candidate and any allowed alternatives, the speaker’s voice and personality metadata, and a few recent intents for repetition control. Include book-inspired behavior only through original character instructions. Exclude passwords, account identity, raw recordings, and unrelated match details.
4. Ask a language model for one or two short lines in a strict schema. Keep its response to `text`, a delivery tag from a small enum, and an optional reference from the allowed alternative IDs. Validate the schema, length, references, and tactical claims against server facts. Use an authored template when analysis or generated text is unavailable.
5. Show the caption as soon as the line is ready. Resolve the audio independently according to the selected voice profile. Check match ID, revision, speaker, and preview ID before publishing or playing the response.

A line like “Send me. Their queen will have to leave the back rank.” requires server evidence that the proposed move gives up the speaking piece and that the queen response is forced or explicitly described as a possibility. An anxious piece can ask the player to reconsider even when a position is strong. Suggestions marked as playable always refer to moves validated by the server.

Use plain text and one or two sentences, with a first-pass limit of 160 characters per spoken line. Apply a short cooldown and a per-game request budget. Trigger evaluation on a stable preview or an explicit ask. Avoid per-square hover calls. Cancel obsolete search, text, and speech work when the preview changes. Allow replies with no audio and support a quiet mode.

## Provider candidates

| Function | First candidate | Evaluation |
| --- | --- | --- |
| Line generation | OpenAI Responses API with `gpt-6-luna`, a strict response schema, and reasoning effort `none` | Benchmark output length, tone consistency, tactical claim accuracy, and request latency. [Model reference](https://developers.openai.com/api/docs/models/gpt-6-luna), [Structured Outputs](https://developers.openai.com/api/docs/guides/structured-outputs) |
| Line generation comparison | Gemini `gemini-3.1-flash-lite` with structured output | Run the same scripted positions and measure reliability, latency, and cost per accepted line. [Gemini model reference](https://aistudio.google.com/docs/models/gemini-3.1-flash-lite) |
| Dynamic speech | ElevenLabs Flash v2.5 with the streaming HTTP endpoint | Measure time to first playable audio by region, intelligibility of chess squares, and consistency across multiple voices. [Models](https://elevenlabs.io/docs/overview/models/), [streaming endpoint](https://elevenlabs.io/docs/api-reference/text-to-speech/stream), [latency guide](https://elevenlabs.io/docs/eleven-api/guides/how-to/best-practices/latency-optimization) |
| Voice comparison | OpenAI `gpt-realtime-2.1-mini` via the Realtime API | Test whether speech matches the approved caption verbatim before considering it as a renderer. The older OpenAI Speech API models have a documented January 2027 shutdown. [OpenAI speech guide](https://developers.openai.com/api/docs/guides/text-to-speech) |
| Recorded playback | Owner-authored audio files and a versioned manifest | Use this for signature reactions, testable fallback audio, and fully recorded profiles. |

Start in caption-only mode with authored lines. Add one text adapter and one speech adapter after running a provider comparison. Measure preview-to-caption and preview-to-first-audible-frame p50 and p95 with cold and warm caches. Prototype targets are under 800 ms to caption and 1.5 s to audio at p95 on the chosen host. These are acceptance targets for measurement. Let the player commit immediately with or without a line. Cap spend per match and deployment. Include generated speech disclosure with any synthetic voice and keep API keys on the server.

## Voice profiles and recording workflow

Give each piece a local voice profile ID. The profile contains locale, fallback order, recording pack version, optional synthesis renderer and provider voice reference, and a mix preset. A piece can use one of the following profiles.

| Profile | Playback policy |
| --- | --- |
| Recorded | Play a matching recorded cue or a caption. No synthesis calls. |
| Synthetic | Synthesize an approved line and fall back to its caption on error. |
| Hybrid | Play a signature recorded cue when one is eligible. Synthesize approved dynamic lines that have no recorded cue. Fall back to captions. |
| Caption only | Keep the dialogue and use silent playback. |

Keep `LineGenerator` and `SpeechRenderer` as separate Go boundaries when implementing this pipeline. A generator receives an explicit dialogue context and produces a draft. A synthesizer receives a validated caption, delivery setting, locale, and voice reference and returns a stream or asset, media type, and optional timing metadata. A recorded renderer looks up a cue from a manifest. The browser consumes a uniform event containing speaker, caption, origin, revision, and a clip or playback recipe. Provider-specific IDs and keys stay behind the renderer boundary.

Record dry mono takes with a consistent microphone setup and keep WAV masters. Export normalized playback files separately. A proposed manifest record contains `clipId`, `voiceProfileId`, `intent`, `locale`, delivery tags, transcript, asset path, optional trim bounds, and weight. Store a few alternate takes for frequent cues. Use the manifest transcript for recorded dialogue captions. Render dynamic square names as spoken text in the caption when synthesis converts notation to words.

Support two recording workflows.

- **Edited takes.** Record a full line in the owner’s voice, trim and level it, then attach it to a character and intent in the pack. The game can adjust per-piece gain, EQ, a short reverb send, or spatial pan in Web Audio. Keep spoken words clear and use a shared loudness target so clips and synthesized speech have similar level.
- **Assembled takes.** Build an authored recipe with an ordered list of clips, trim points, small gaps, and gain adjustments. Use compatible phrase boundaries and short crossfades for recorded alternatives. Store the complete transcript in the recipe for captioning. Preview and listen back before assigning a recipe to live cues.

Retain raw masters outside the distributed pack. Use versioned assets so restored matches or replays can identify the recording that originally played. Optional voice cloning is a separate opt-in path for the owner’s own recordings or a contributor with documented consent. It stores only the vendor voice reference in the runtime profile. Keep masters private and support deletion of associated assets and provider voice IDs. The recording and mixing paths work without cloning. [ElevenLabs consent and setup for Instant Voice Cloning](https://elevenlabs.io/docs/eleven-creative/voices/voice-cloning/instant-voice-cloning)

Cache only completed reusable clips using the renderer, model, voice profile version, locale, delivery setting, and line text. Separate private assets from globally reusable assets and discard stale previews. Track failures, cancellation, cache hit rate, and latency without logging credentials or raw recordings. Caption visibility, volume, interruption, and timing remain under browser control.

# AI, conversation, and voice integrations

## Voice direction

All pieces speak in British English with a magical, proper register and occasional period phrasing. Character voices vary in age, accent, pace, and temperament. Use original names and lines. Each piece's name and voice can be changed in **My Pieces**. Learned personality and relationships come from play.

Stream dialogue and synthesis. Start showing approved captions before audio completes. Compare playback latency with the native board and both clients active. Use live synthesis first and support the owner's recordings through the same voice profiles.

## Inference profiles

Ask the player to choose Local, Cloud, or Hybrid during setup. Keep the profile selector available during matches. Each stage shows its execution location, selected model or service, estimated resource use, and setup or download requirements. Choose stages independently in Hybrid. The player can switch at any time. Apply a profile change to subsequent requests once its required setup is complete. Cancel incompatible in-flight requests when the player switches provider or disables microphone processing.

| Profile | Dialogue | Synthesis |
| --- | --- | --- |
| Local | Small model on the player's machine | Local speech model or installed recordings |
| Cloud | Hosted streaming language model | Hosted streaming speech provider |
| Hybrid | Local or hosted | Local or hosted, including CPU Kokoro with a hosted LLM |

Microphone processing has its own setting. Default to local transcription for every profile and allow an explicit cloud selection. A fully cloud setup uses hosted dialogue, synthesis, and an opted-in hosted recognizer.

Use an **NVIDIA RTX 3070 with 8 GB of VRAM** as the first local GPU benchmark. Exercise the Windows and Linux builds with the board and selected models running together. Record time to first caption, first playable audio, generation rate, peak VRAM, frame timing, device failure, and cancellation. The benchmark is an acceptance target. Determine model sizes and quantization, monitor memory pressure from textures and both stages, and keep a CPU TTS option. Keep model downloads explicit and record their source, digest, size, license, language, and runtime compatibility. Local inference runs on the player's machine. An online match still uses the authoritative server and relays shared dialogue where permitted.

### Adapter candidates

| Capability | Candidate fixtures and prototype providers |
| --- | --- |
| Chess analysis and engine opponent | Deterministic fixture and Stockfish over UCI. Bound process count, search time or nodes, memory, and response size. Keep bot decisions separate from private move evaluation. [Stockfish UCI](https://github.com/official-stockfish/Stockfish/wiki/UCI-Protocol-and-Stockfish-Commands) |
| Local dialogue | Small quantized GGUF model through llama.cpp. Compare hardware backends and keep native window startup independent of model installation. [llama.cpp](https://github.com/ggml-org/llama.cpp) |
| Local voice | Kokoro-82M with a CPU-capable runtime and British English voice samples. Measure first audio using sentence-sized chunks. [Kokoro-82M model card](https://huggingface.co/hexgrad/Kokoro-82M) |
| Local transcription | whisper.cpp on short utterances with partial display where supported. Validate piece names and chess coordinates against a fixed test corpus. [whisper.cpp](https://github.com/ggml-org/whisper.cpp) |
| Cloud dialogue | Compare OpenAI and Gemini on latency, British character delivery, schema validation, context size, and cost per match. [OpenAI structured outputs](https://developers.openai.com/api/docs/guides/structured-outputs), [Gemini structured output](https://ai.google.dev/gemini-api/docs/structured-output) |
| Cloud voice | Compare a streaming ElevenLabs adapter and an alternate streaming provider using the same approved British voice samples. [ElevenLabs streaming TTS](https://elevenlabs.io/docs/api-reference/text-to-speech/stream), [OpenAI text to speech](https://developers.openai.com/api/docs/guides/text-to-speech) |
| Cloud transcription | Compare streaming recognition and bounded utterance APIs with background noise and piece names. [OpenAI speech to text](https://developers.openai.com/api/docs/guides/speech-to-text), [Google streaming recognition](https://docs.cloud.google.com/speech-to-text/docs/streaming-recognize) |

AI runtimes are libraries or bounded companion processes. App integrations remain in Odin. Set concurrent work, per-request deadlines, per-account quotas, and a deployment spend ceiling before opening paid providers. Provider secrets stay in server configuration. Prototype models and voice sets are candidates pending [D10](decisions.md#open-choices).

## Adapter contracts

The [Gate 0 voice contract](gate-0-voice.md) defines the checked Odin inputs and events for these ports and the offline fixture suite.

Use application-owned request and event types. Define Odin procedure tables for provider lifecycle, request start, event read, cancellation, and cleanup. Each stage has an explicit capability record for formats, locales, streaming, devices, and size limits. Register a new provider by adding its adapter and configuration entry. Match rules, progression, voice packs, and renderer code consume the same application types for each provider.

| Port | Request | Application events or result |
| --- | --- | --- |
| Position evaluator | Versioned UCI history, position, candidate, role, bounded search profile | Score perspective, best and candidate scores, confidence and bounds, principal variation, engine/profile version, failure |
| Dialogue generator | Approved intent, eligible references, allowed facts, audience, context budget, locale | Bounded caption draft chunks, delivery tag, final line, cancellation or failure |
| Speech renderer | Approved caption chunk or recording cue, voice profile, delivery, deadline | PCM or supported encoded chunks, completion, source and provenance |
| Speech recognizer | Bounded audio input, mic session, locale, selected capture mode | Partial transcript, final transcript, end reason, optional confidence |

All streamed events carry request ID, sequence, and generation. Late events from superseded operations are discarded. Provider errors return application status and context suitable for the player's visibility. Provider responses carry no commit authority. Fixtures exercise malformed output, missing capabilities, cancellation, expiry, budget exhaustion, and cleanup.

## Authority, streaming, and audience

1. An **Inspect**, quick action, text, or finalized speech request names a friendly piece and its current match context. The server validates seat, piece binding, audience, and applicable revision. Either-turn conversations may continue across board revisions. A move-bound objection or bargain expires when the referenced revision changes.
2. The server selects social intent from trust, learned traits, temporary mood, and allegiance. Private engine evaluations can classify self-preservation risk. Public and private dialogue facts omit engine scores, future lines, and recommended chess moves. A client-side model receives only facts the authenticated seat may read.
3. The LLM streams candidate text. Buffer and validate complete phrases before publishing captions or sending them to TTS. Validate text size, permitted piece references, and content policy. On a timeout or rejected draft, show a matching authored caption. The server owns speaker, intent, audience, event ID, and bargain terms.
4. The speech adapter streams approved text to audio. Native playback uses an ordered queue with bounded jitter buffering. Captions and approved choices work while audio is loading, muted, or unavailable. Clock, move submission, and settlement stay independent of inference.
5. For a shared line rendered locally, send the caption and compressed audio to the server relay. Use a bounded, versioned Opus format for the candidate relay. The server validates sender and seat, event ID, declared audience, caption and chunk sequence, codec, frame size, rate, and budget before forwarding. The recipient sees the approved caption and can mute or use an authored audio fallback. Relayed waveform bytes are untrusted client output. Enable peer-rendered audio after abuse controls, recipient preferences, and reporting tests pass. Cloud lines use the same permission and event contract. [Opus codec](https://opus-codec.org/)
6. Share a piece's formal objection or bargain and the announcement when a player locks in an order. Deliver the lock-in announcement even if the piece refuses or the order never becomes a committed move. A locked-in order is a presentation event tied to a revision and request ID. A separate server command validates and commits the chess move. Announce the ordered piece and destination to the opponent. Use the locked order's fields and put any objection or outcome in its own event.
7. Generate private lines for the owning seat only. Keep private free-form conversations, raw microphone input, transcripts, analysis details, and private synth audio out of opponent snapshots, relay topics, and shared replays. A formal bargain can become public with its own approved caption. The conversation that led to it keeps its existing audience.

## Open microphone and spoken orders

Use native capture and playback adapters. Prototype miniaudio for audio device selection, capture, playback, and buffering behind Odin code. Offer a conversation-scoped mic and an opt-in match-wide mic with the selected piece, visible listening state, and **Mute** and **Stop** controls. Denied permission, missing devices, and transcription failures leave text and quick actions usable. [Odin miniaudio bindings](https://pkg.odin-lang.org/vendor/miniaudio/)

| Step | Expected behavior |
| --- | --- |
| Capture | Scope input to a mic session. Bound duration and rate. Stop on mute, session end, permission loss, or match exit. A target change discards stale partial text. |
| Transcribe | Render partial text locally and resolve actions only from final text. Default to local transcription. Cloud recognition requires explicit selection. Show the selected processing location and any setup needed. Keep raw input out of request logs and match storage. |
| Route | Resolve speech to conversation, an ambiguous request, or a move draft. Match move drafts against the current turn and legal candidates. Off-turn speech can affect conversation and mood. |
| Confirm | Show source, destination, and promotion. Ask the player to resolve ambiguity and confirm on screen. Unconfirmed or stale speech has no chess effect. |
| Submit | Use the same server command and revision validation as a board click. |

## Owner recordings and mixing

Use a voice profile that carries a locale, delivery tags, consent and rights references, and approved source mappings. Import private WAV masters offline. A recording pack maps cue IDs to captioned takes or a recipe with clip order, trim, gain, gap and crossfade. Build a published, versioned pack from the approved mixes. Keep assembly independent of the renderer so a line can use a full take, a mixed recording, or live synthesis. Use a scripted cue or caption when the profile has no suitable recording. Voice cloning requires separate owner approval and rights verification. [Recording workflow](../docs/dialogue-and-voice.md)

## Integration checks

- Use the same dialogue fixture in Local, Cloud, and Hybrid. Verify the settings display execution location, the routing matches, and provider switches preserve the match.
- Record separate latency for model start, first approved caption, first playable audio, and playback completion on Windows and Linux. Run a cold model load and a warm match session on the target GPU.
- Verify both seats hear an objection, a formal bargain, and an order lock-in followed by a refusal. Verify a private conversation reaches only its owner and the refusal fixture leaves the board at the same revision until a move is accepted. Reject replayed, unauthorized, and oversized chunks.
- Verify a hallucinated move request, canceled mic session, unavailable GPU, and vendor timeout leave standard chess and turn ownership intact. Confirm a spoken legal move through the normal command.
- Assemble an owner recording pack from a full take and a mixed cue. Play each with matching captions through the same profile interface as live audio.

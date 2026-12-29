# Dialogue and voice

The [AI and voice specification](../development/ai-and-voice.md) defines streaming dialogue, British voice direction, inference profiles, provider candidates, open mic, and authorized audio audiences. This page defines how to prepare and version owner-recorded lines.

## Desktop playtest

The **Voice** screen routes approved dialogue to optional local eSpeak NG synthesis in British English, matching PCM WAV cues, or captions. The bundled [playtest cues](../assets/voice/README.md) cover selected authored lines. Speech mute and capture sounds have independent controls. Cloud routes show an availability message and the app falls back to captions.

Microphone capture uses optional SDL2, PocketSphinx, and SphinxBase libraries with the English acoustic model. On Linux the default model location is `/usr/share/pocketsphinx/model/en-us`. On Windows set `WIZARDS_SPEECH_MODEL` and install the compatible legacy DLLs. A model directory contains `en-us` and `cmudict-en-us.dict`. Capture starts only after **Start mic** and lasts up to five seconds. Use **Test transcript** for the same command parser without a microphone. A recognised order goes through **Review order** and board confirmation.

## Voice profiles

A piece selects a voice profile by internal ID. The profile specifies a locale, recording pack version, optional synthesis adapter, delivery tags, and playback policy. Local, Cloud, and Hybrid describe where the stages execute. A profile's playback policy decides how a line becomes audible.

| Playback policy | Behavior |
| --- | --- |
| Recorded cues | Play a matching approved take or cue recipe with its caption. |
| Dynamic voice | Synthesize approved dialogue with the selected voice profile and keep the caption available. |
| Recorded cues with synthesis | Use an eligible recorded cue first. Synthesize dynamic lines through the configured fallback. |
| Captions | Present the approved caption and interaction controls. |

The local match and dialogue rules select the speaker, side, intent, and social action. Optimistically rendered audio or voice text has no authority over the result. The native client plays normalized events with speaker, caption, sequence, origin, revision, and optional stream or recording reference.

## Record and assemble lines

1. Record dry mono WAV masters. Give each take a stable cue ID, role or profile, locale, transcript, and delivery tags. Record multiple takes for frequent intents such as an objection, a capture reaction, or a named-piece greeting.
2. Edit complete lines or assemble a recipe from approved clips. A recipe contains ordered clip IDs, trim, gain, gaps, and optional crossfades. Use compatible phrase boundaries and keep the complete transcript with the recipe. Audition it before publishing.
3. Export normalized playback assets. Keep masters and unpublished drafts out of distributed packs. Record their owner, rights, provenance, and original IDs. Loudness-match recorded and synthesized playback so a fallback preserves listening level.
4. Version the published pack and voice profile. The same runtime interface can play the owner recording and synthesized speech. The caption stays available when the cue is missing or audio is disabled.

Apply per-piece volume, pan, or effects in a native audio adapter. Capture sounds and speech have independent sliders. Keep camera and playback controls usable during a running line. Optional voice cloning requires explicit approval for the recorded voice and management of the vendor's profile ID and deletion path. [ElevenLabs voice cloning setup](https://elevenlabs.io/docs/eleven-creative/voices/voice-cloning/instant-voice-cloning)

Cache reusable completed clips by adapter, model, profile version, locale, delivery, and caption or cue ID. Keep private playback account-scoped and exclude raw recordings from logs. Expire interrupted streams and stale captions.

# Native build and deployment

The Windows and Linux releases are desktop packages. The first release service targets Linux. macOS follows once window, input, microphone, authentication handoff, packaging, and signing are verified on that platform. Steam is the primary distribution target. [Steamworks release documentation](https://partner.steamgames.com/doc/store/releasing)

## Development

Use the [README commands](../README.md#run-on-linux). Create a fresh native development database. Launch two client processes with separate test sign-ins and share the match code between them. A rebuild and restart are required after editing Odin source.

## Planned release topology

- Ship a native executable, approved assets and licenses, and any required native libraries. Provide verified optional local model downloads. Build and smoke-test each package on its target operating system.
- Start with one small Linux instance, a TLS termination layer, persistent storage, and automated SQLite backups. Measure CPU, memory, disk I/O, and transferred audio for representative concurrent matches before selecting an instance size. Price authentication, Stockfish workers, and each paid AI call separately from the host.
- Bind the authority service to its private listener. Expose only the versioned release protocol and registered OAuth callbacks through the HTTPS edge. Set request limits, readiness and health checks, connection deadlines, and worker caps. The current development binary accepts loopback fixtures only.
- Use separate production credentials, database, storage paths, and configuration. Test backup restore, identity verification, reconnect, and result settlement before rollout. [Authentication](authentication.md), [Data migration](data-migration.md)
- Move to managed PostgreSQL when write contention, backups, operational needs, or additional process instances justify it. Implement the same repository contracts and test seat ownership, optimistic revision writes, migrations, transaction ordering, rating idempotency, and job leases against both stores.

## Cost controls

Run paid dialogue, TTS and transcription behind per-operation budgets, per-account and deployment quotas, and provider circuit breakers. Set engine and media worker concurrency independently. Keep model downloads separate from routine game traffic. The **Local** and **Hybrid** profiles shift eligible compute to a player's machine. Shared audio still consumes server bandwidth. Measure spend by match and profile before fixing launch quotas. [Inference profiles](../development/ai-and-voice.md#inference-profiles)

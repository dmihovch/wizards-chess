# Native build and release

The [README](../README.md#run-on-linux) describes the single-app build. Windows and Linux are the first desktop targets. macOS follows platform-native packaging, input, and audio checks.

## Desktop package

- Bundle the Odin/Raylib executable, approved models, license files, and any required native libraries. The current engine compiles into the app.
- Verify one local game across startup, saving, reopening, and load failure. Verify export and import between independent profiles and test archive version errors.
- Keep model downloads and optional cloud AI setup separate from game startup. Configure provider credentials outside the save repository.
- Test Linux and Windows builds and launch on their target platforms. Steam is the primary distribution target.

Local app data and manually transferred archives carry saves between devices. [Local saves and archives](data-migration.md)

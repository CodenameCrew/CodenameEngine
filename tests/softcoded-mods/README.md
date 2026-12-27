# Tune Engine softcoded test mods

These packages are small, self-contained smoke tests for the mod loader and
HScript runtime. They do not include game assets and are safe to remove after
testing.

## Build

Run `./build-packages.sh` from this directory. The generated ZIP files are
written to `packages/`; each archive has `data/` at its root so it can be
installed directly by the engine's mod loader.

## Run

Copy the ZIP files into the engine's `mods/` directory, launch Tune Engine,
open the Mods menu, and load each test mod. Check the engine console/log for
the `PASS` messages below. A missing message or a `FAIL` message means that
test did not pass.

- **Config smoke test** checks that the mod's `NAME`, `AUTHOR`, and
  `API_VERSION` values are read from `data/config/modpack.ini`.
- **Global script smoke test** checks that a mod-provided global script
  receives `postUpdate` and `postStateSwitch` callbacks.

The test mods use the current mod API version (`4`). Update that value when
the engine's `Flags.CURRENT_API_VERSION` changes.

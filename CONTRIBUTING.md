# Contributing to Cadence

Read the [design brief](docs/Design.md) and [local history guide](docs/History.md) before proposing a change. Install the workbook dependency and run `python3 -m unittest discover -v`. Set `PYTHONPATH` to a trusted Bridge checkout’s `src` directory to include the upstream parser and consolidation comparisons.

## Reproduce CI Verify

Every push and pull request runs [CI Verify](.github/workflows/ci.yml) on Python 3.11.
Use an isolated virtual environment and a trusted checkout of the public
[Bridge parser](https://github.com/joshuawyadao/MacroFactor-Workout-Bridge/tree/61713ac793bdad58a5ea7cc95e55c0ab9348b1d7/src)
at the revision pinned in the workflow. From Cadence’s root, with the Bridge
checkout in a sibling folder, run the following commands.

```sh
python3 -m pip install --only-binary=:all: --require-hashes -r requirements-ci.txt
python3 -m pip check
python3 -m compileall -q cadence saturday tests tools
PYTHONPATH="../MacroFactor-Workout-Bridge/src" python3 -B -m tools.verify
```

Keep the temporary directory outside the checkout. CI uses the runner's temporary
directory and synthetic fixtures only. It fails on errors, failures, skipped tests
or empty discovery. Ordinary local unittest discovery skips comparisons against upstream Bridge code
when that checkout is absent. CI exercises the real Bridge archive workflow on
synthetic fixtures without accessing accounts or uploading reports. Keep the pinned workbook versions within
the range in `requirements.txt` when updating their wheel hashes.

## Work with synthetic data

The [Native recap workflow](.github/workflows/recap.yml) runs these checks on pull requests and pushes to main. Reproduce them on a Mac with Xcode, an installed iOS runtime supporting iPhone 16e and a local Python 3.11+ installation.

```sh
sh tests/check_dashboard.sh
sh tests/check_paired_sync.sh
sh tests/check_dashboard.sh --iphone
```

The default Mac checks use background-only executables. The optional dashboard `--foreground` mode uses normal application event routing and can take focus. The iPhone check creates a private simulator set, boots only a new device and deletes it on exit. Set `CADENCE_IOS_RUNTIME` to a compatible identifier from `xcrun simctl list runtimes` to select an installed runtime. See [dashboard verification](docs/Dashboard.md#verification) for remaining physical checks.

On Mac, run `sh tests/check_dashboard.sh` for Swift summary checks and synthetic layouts. Run `sh tests/check_paired_sync.sh` for Bonjour discovery, encrypted pairing, scheduling, reconnects, offline review recovery and revocation. It uses ephemeral credentials, a temporary home and the bundled history code with Python 3.11+. Allow local networking for this test. Run `sh tests/check_health_sync.sh` for the one-time Python TLS receiver on loopback. The Python suite also needs loopback sockets and `/usr/bin/openssl`. See the [dashboard guide](docs/Dashboard.md) for native builds and the [pairing guide](docs/HealthSync.md#verify) for physical-device checks.

Run `sh tests/check_workout_bridge.sh` on Mac for connection, recovery, automatic checks and synthetic sheet layouts. The paired sync test also delivers a bundled workout import to the phone cache. Python's normal test discovery exercises synthetic Bridge manifests, archives, CSV and XLSX files. Cadence's isolated Mac bundle includes the adapted parser under `cadence/_bridge`, with its [MIT license](cadence/_bridge/LICENSE) and [source provenance](cadence/_bridge/PROVENANCE.md). Keep its behavior checked against the public Bridge revision pinned in CI when changing it. Never use a personal Bridge workspace as a fixture.

Run `sh tests/check_macrofactor_export.sh` for the Mac export control guards. The Workout Bridge check covers scheduling, test gating and recovery. `tests/test_workout_export.py` exercises synthetic log publication, duplicate bytes and rejected files. Preserve the workout-only boundary and use synthetic files for every test. An automated export depends on an installed, signed-in MacroFactor Workouts app and Cadence Accessibility permission, so a developer machine without those can verify the guards and importer without driving a live account.

Keep the optional Workouts sidebar reader scoped to its foreground window. Synthetic tests should cover the labeled Accessibility route, an unlabeled More with window-specific in-memory recognition, missing Screen & System Audio Recording access, unsupported layouts and stale windows. **Open export screen** may navigate but must not press Export or change the range. The permission prompt belongs to the explicit **Allow screen access…** action and must never appear during a scheduled export.

The Mac **MacroFactor** setup suggests Bridge's saved workspace or a managed workspace near a known installation. Keep discovery bounded, validate the structure, and test missing or ambiguous paths with synthetic directories. Suggestions must not import history until confirmed. Exercise discovery in `tests/CheckWorkoutDiscovery.swift`. Cover **Connect history only**, **Connect & Test Sync**, permission changes, retries and retained schedule settings in `tests/CheckWorkoutBridge.swift`.

- Keep all personal files outside the checkout, including the original project handoff, previews, device exports, generated reports and coach workbooks. Never share a pairing code or paste one into a bug report.
- Invent examples from scratch. Even a small extract with names removed can reveal personal details through timestamps, routes or device identifiers.
- Use fictional values in bug reports and screenshots. Describe coverage problems with a small example, such as two records representing the same workout or a day with no food log.
- Preserve the independent Bridge workflow. Workbook changes must remain subject to explicit review and approval.

## App identity

The native mark, icon and header live in [CadenceBrand.swift](Dashboard/CadenceBrand.swift). To regenerate the Mac and iPhone icons after changing the artwork, run the following from the project root on macOS.

```sh
mkdir -p .build
swiftc Dashboard/History.swift Dashboard/CadenceBrand.swift tools/RenderIcons.swift -o .build/render-icons
.build/render-icons
```

The [SVG banner](docs/sunrise.svg) is shared by the README and the self-contained HTML review. Keep it free of scripts, embedded private data and external resources. The earlier bundle identifier, Keychain service, Bonjour type and wire identifiers remain stable for existing installs. Keep the old command working when updating the Python entry point.

## Before sharing

Stage specific files and inspect both filenames and contents with `git status --short` and `git diff --cached`. Check every commit in the branch, including deleted files. Inspect images and other binary files separately.

The [ignore rules](.gitignore) catch common filenames. They cannot identify sensitive content in arbitrary files or remove data from Git history. Use `git check-ignore -v -- path/to/file` to investigate an exclusion.

Keep changes focused. In a pull request, explain the behavior, how you verified it and any limitations. See [SECURITY.md](SECURITY.md) for sensitive reports.

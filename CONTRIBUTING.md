# Contributing to Saturday

Read the [design brief](docs/Design.md) and [local history guide](docs/History.md) before proposing a change. Install the workbook dependency and run `python3 -m unittest discover -v`. Set `PYTHONPATH` to a trusted Bridge checkout’s `src` directory to include the workout import integration test.

## Work with synthetic data

Run `sh tests/check_dashboard.sh` on Mac for the Swift summary checks and synthetic layouts. See the [dashboard guide](docs/Dashboard.md) for the native build steps.

- Keep all personal files outside the checkout, including the original project handoff, previews, device exports, generated reports and coach workbooks.
- Invent examples from scratch. Even a small extract with names removed can reveal personal details through timestamps, routes or device identifiers.
- Use fictional values in bug reports and screenshots. Describe coverage problems with a small example, such as two records representing the same workout or a day with no food log.
- Preserve the independent Bridge workflow. Workbook changes must remain subject to explicit review and approval.

## Before sharing

Stage specific files and inspect both filenames and contents with `git status --short` and `git diff --cached`. Check every commit in the branch, including deleted files. Inspect images and other binary files separately.

The [ignore rules](.gitignore) catch common filenames. They cannot identify sensitive content in arbitrary files or remove data from Git history. Use `git check-ignore -v -- path/to/file` to investigate an exclusion.

Keep changes focused. In a pull request, explain the behavior, how you verified it and any limitations. See [SECURITY.md](SECURITY.md) for sensitive reports.

"""Read only manifest-backed MacroFactor workout archives from a chosen workspace."""

from dataclasses import dataclass
from datetime import date, datetime
from hashlib import file_digest
import json
from pathlib import Path
import re


class WorkspaceError(ValueError):
    """The selected folder is not a reachable Bridge workspace."""


class EmptyWorkspace(ValueError):
    """The workspace has no archived workout export yet."""


class InvalidArchive(ValueError):
    """A managed workout entry failed integrity checks."""


@dataclass(frozen=True)
class Archive:
    path: Path
    digest: str
    modified: float
    first: date
    last: date
    count: int | None


_HASH = re.compile(r"[0-9a-f]{64}\Z")


def _date(value):
    if not isinstance(value, str):
        raise InvalidArchive("Invalid workout archive metadata.")
    try:
        parsed = date.fromisoformat(value)
    except ValueError as exc:
        raise InvalidArchive("Invalid workout archive metadata.") from exc
    if parsed.isoformat() != value:
        raise InvalidArchive("Invalid workout archive metadata.")
    return parsed


def _digest(path: Path):
    with path.open("rb") as stream:
        return file_digest(stream, "sha256").hexdigest()


def archives(root: Path) -> tuple[Archive, ...]:
    """Return verified workout snapshots without modifying Bridge's workspace.

    Old manifests may contain absolute paths from before a workspace move. Only
    their basename is used after confirming the original archive path shape.
    """
    root = Path(root).expanduser()
    if root.is_symlink() or not root.is_dir():
        raise WorkspaceError("Choose a reachable MacroFactor Workout Bridge local-data folder.")
    folder = root / "archive" / "macrofactor"
    manifests = root / "manifests"
    for path in (root / "inbox", root / "inbox/macrofactor", root / "archive", folder, manifests):
        if path.is_symlink() or not path.is_dir():
            raise WorkspaceError("Choose the managed Bridge local-data folder.")

    selected: dict[str, Archive] = {}
    hashes: dict[Path, str] = {}
    undated: set[str] = set()
    try:
        manifest_files = sorted(p for p in manifests.iterdir() if p.name.endswith("--ingest.json"))
        for manifest in manifest_files:
            if manifest.is_symlink() or not manifest.is_file():
                raise InvalidArchive("A Bridge manifest is unsafe.")
            payload = json.loads(manifest.read_text(encoding="utf-8"))
            if not isinstance(payload, dict) or not isinstance(payload.get("entries"), list):
                raise InvalidArchive("A Bridge manifest is invalid.")
            version = payload.get("schema_version")
            for item in payload["entries"]:
                if not isinstance(item, dict):
                    raise InvalidArchive("A Bridge manifest is invalid.")
                if item.get("kind") != "macrofactor":
                    continue
                recorded = item.get("archive")
                digest = item.get("sha256")
                if (not isinstance(recorded, str) or not isinstance(digest, str) or
                        not _HASH.fullmatch(digest)):
                    raise InvalidArchive("A workout archive entry is invalid.")
                relative = Path(recorded)
                if (".." in relative.parts or relative.parts[-3:-1] != ("archive", "macrofactor")
                        or relative.suffix.lower() not in {".csv", ".xlsx"}):
                    raise InvalidArchive("A workout archive path is invalid.")
                path = folder / relative.name
                if path.is_symlink() or not path.is_file() or path.resolve().parent != folder.resolve():
                    raise InvalidArchive("A workout archive is missing or unsafe.")
                if path not in hashes:
                    hashes[path] = _digest(path)
                if hashes[path] != digest:
                    raise InvalidArchive("A workout archive changed after validation.")
                metadata = item.get("validation")
                if not isinstance(metadata, dict):
                    raise InvalidArchive("Workout archive metadata is invalid.")
                first, last = _date(metadata.get("first_workout")), _date(metadata.get("last_workout"))
                count = metadata.get("row_count")
                if first > last or (count is not None and (type(count) is not int or count < 1)):
                    raise InvalidArchive("Workout archive metadata is invalid.")
                # Version 1 omitted the timestamp used to rank competing exports.
                # Only a verified, dated copy of the same bytes can supply it.
                if type(version) is int and version == 1 and "source_modified_at" not in item:
                    undated.add(digest)
                    continue
                stamp = datetime.fromisoformat(item.get("source_modified_at"))
                if stamp.tzinfo is None:
                    raise InvalidArchive("Workout archive timestamp is invalid.")
                candidate = Archive(path, digest, stamp.timestamp(), first, last, count)
                prior = selected.get(digest)
                if prior is None or (candidate.modified, str(candidate.path)) > (prior.modified, str(prior.path)):
                    selected[digest] = candidate
    except InvalidArchive:
        raise
    except (OSError, TypeError, ValueError, OverflowError, RuntimeError) as exc:
        raise InvalidArchive("A Bridge workout archive could not be verified.") from exc
    if not undated.issubset(selected):
        raise InvalidArchive("An older workout archive needs a verified copy with a source timestamp.")
    if not selected:
        raise EmptyWorkspace("This Bridge workspace has no archived workouts yet.")
    return tuple(sorted(selected.values(), key=lambda item: (item.first, item.last, item.digest)))

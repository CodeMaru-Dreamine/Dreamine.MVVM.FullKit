"""Create a lossless runtime representation only after independent validation."""
import gzip
import hashlib
import json
import sys
from pathlib import Path


def pack(directory: Path) -> None:
    source = directory / "instances.json"
    archive = directory / "instances.json.gz"
    manifest = directory / "manifest.json"
    metadata = json.loads(manifest.read_text(encoding="utf-8-sig"))
    digest = hashlib.sha256()
    temporary = archive.with_suffix(".gz.tmp")
    with source.open("rb") as raw, temporary.open("wb") as target:
        with gzip.GzipFile(fileobj=target, filename="", mode="wb", mtime=0, compresslevel=5) as compressed:
            for chunk in iter(lambda: raw.read(1024 * 1024), b""):
                digest.update(chunk)
                compressed.write(chunk)
    with gzip.open(temporary, "rb") as check:
        if hashlib.file_digest(check, "sha256").digest() != digest.digest():
            raise ValueError("Compressed ontology content changed")
    metadata["instancesSha256"] = digest.hexdigest()
    metadata["instancesBytes"] = source.stat().st_size
    metadata["compressedBytes"] = temporary.stat().st_size
    temporary.replace(archive)
    pending = manifest.with_suffix(".json.tmp")
    pending.write_text(json.dumps(metadata, ensure_ascii=False, indent=2), encoding="utf-8")
    pending.replace(manifest)
    print(f"Ontology instance bytes: {source.stat().st_size} -> {archive.stat().st_size} (verified)")


if __name__ == "__main__":
    pack(Path(sys.argv[1]))

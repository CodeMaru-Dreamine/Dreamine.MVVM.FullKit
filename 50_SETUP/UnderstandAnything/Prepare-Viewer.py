"""Provision the pinned upstream public viewer for the isolated documentation smoke test."""
from pathlib import Path
import hashlib
import io
import sys
import tarfile
import urllib.request

SOURCE = "https://github.com/KnowifyLab/Understand-Anything/releases/download/v2.9.0/understand-anything-viewer.tgz"
DIGEST = "a8626ff3ad90041e807bfdb8994eefdd986e891593c4759d08222667e5405330"


def prepare(root, payload):
    if hashlib.sha256(payload).hexdigest() != DIGEST:
        raise ValueError("Unexpected upstream viewer digest")
    output = root / ".ua/public-dashboard-build"
    output.mkdir(parents=True, exist_ok=False)
    with tarfile.open(fileobj=io.BytesIO(payload), mode="r:gz") as archive:
        for item in archive:
            if not item.isfile() or not item.name.startswith("package/dist/"):
                continue
            target = (output / item.name.removeprefix("package/dist/")).resolve()
            target.relative_to(output)
            target.parent.mkdir(parents=True, exist_ok=True)
            body = archive.extractfile(item).read()
            if target.suffix == ".html":
                body = body.replace(b'="/assets/', b'="/understand/graph/assets/')
                body = body.replace(b'="/favicon.svg', b'="/understand/graph/favicon.svg')
            with target.open("xb") as file:
                file.write(body)
    print(f"Dashboard {DIGEST} from {SOURCE}")


if __name__ == "__main__":
    if len(sys.argv) == 3:
        data = Path(sys.argv[2]).read_bytes()
    else:
        with urllib.request.urlopen(SOURCE, timeout=60) as response:
            data = response.read()
    prepare(Path(sys.argv[1]).resolve(strict=True), data)

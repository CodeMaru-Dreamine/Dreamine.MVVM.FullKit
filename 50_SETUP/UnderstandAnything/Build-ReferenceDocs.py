"""Build the bilingual Doxygen inputs required by the static catalog tests in a disposable checkout."""
import json
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def project_metadata(path):
    project = ET.parse(path)
    def first(*tags):
        for key in tags:
            for item in project.findall(f".//{{*}}{key}"):
                if item.text and item.text.strip() and "$(" not in item.text:
                    return item.text.strip()
        return path.stem

    return first("PackageId", "AssemblyName", "Title"), first("AssemblyName")


def copy_readmes(source, target):
    target.mkdir(parents=True, exist_ok=True)
    for name in ("README.md", "README_KO.md"):
        match = next((item for item in source.iterdir() if item.name.casefold() == name.casefold()), None)
        if match and not (target / name).exists():
            shutil.copyfile(match, target / name)


def build_docs(root, doxygen):
    sources = root / "20_SOURCES"
    docs = root / "10_DOCUMENTS/Doxygen"
    wwwroot = sources / "000. Project/010. App/Dreamine.Web/wwwroot"
    manifest = root / "50_SETUP/UnderstandAnything/project-manifest.json"
    projects = json.loads(manifest.read_text(encoding="utf-8-sig"))["sourceProjects"]
    for project in projects:
        file = (root / project["projectFile"]).resolve(strict=True)
        category = file.relative_to(sources).parts[0]
        display, assembly = project_metadata(file)
        if not all(re.fullmatch(r"[\w. -]+", item) and item not in (".", "..") for item in (display, assembly)):
            raise ValueError(f"Unexpected project identity at {file.name}")
        if category == "100. Library":
            copy_readmes(file.parent, wwwroot / "xmldocs" / assembly)
        for language, locale in (("English", "EN"), ("Korean", "KR")):
            target = (docs / category / display / locale).resolve()
            target.relative_to(docs)
            target.mkdir(parents=True, exist_ok=True)
            config = file.parent / f"Doxyfile.{locale.lower()}"
            template = config.read_text(encoding="utf-8-sig") if config.is_file() else (
                'INPUT = "."\nRECURSIVE = YES\nFILE_PATTERNS = *.cs *.xaml\n'
                'EXTRACT_ALL = YES\nEXCLUDE = bin obj .git .vs node_modules TestResults wwwroot\n'
            )
            # Keep the source configuration intact. No Graphviz dependency is needed for the HTML/XML fixture.
            settings = f"""
PROJECT_NAME = "{display}"
OUTPUT_DIRECTORY = "{target.as_posix()}"
OUTPUT_LANGUAGE = {language}
ENABLED_SECTIONS = {locale}
GENERATE_HTML = YES
GENERATE_XML = YES
HAVE_DOT = NO
WARN_LOGFILE = "{(target / "warnings.log").as_posix()}"
QUIET = YES
"""
            result = subprocess.run([doxygen, "-"], cwd=file.parent, input=(template + settings).encode("utf-8"),
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=240)
            (target / "build.log").write_bytes(result.stdout)
            if result.returncode or not all((target / name).is_file() for name in ("html/index.html", "xml/index.xml")):
                raise RuntimeError(f"{display} {locale} Doxygen generation failed. Inspect {target}/build.log")
        print(f"Doxygen EN/KR {display}", flush=True)


if __name__ == "__main__":
    checkout = Path(sys.argv[1]).resolve(strict=True)
    tool = os.environ.get("DOXYGEN_EXE") or shutil.which("doxygen")
    if not tool:
        raise SystemExit("Add Doxygen to the process PATH or specify DOXYGEN_EXE.")
    build_docs(checkout, tool)

"""After fetching origin/main, prepare the next internal build once for this branch."""
import argparse
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GRADLE = Path("android/app/build.gradle")
NOTES = ROOT / "android/test-notes.txt"
CODE = re.compile(r"(?m)^[ \t]*versionCode[ \t]+([1-9][0-9]*)[ \t]*\r?$")


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, encoding="utf-8").strip()


def version(text):
    codes = CODE.findall(text)
    if len(codes) != 1:
        raise SystemExit("Expected one integer versionCode in android/app/build.gradle.")
    return int(codes[0])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("notes", help="Brief English test notes for this change (up to 500 characters)")
    note = parser.parse_args().notes.strip()
    if not note or len(note.encode("utf-16-le")) > 1000:
        parser.error("Provide 1 to 500 characters of test notes.")

    base = git("merge-base", "HEAD", "origin/main")
    previous = version(git("show", f"origin/main:{GRADLE.as_posix()}"))
    if version(git("show", f"{base}:{GRADLE.as_posix()}")) != previous:
        raise SystemExit("Android changed on main. Integrate origin/main before preparing this release.")
    path = ROOT / GRADLE
    source = path.read_bytes().decode("utf-8")
    current = version(source)
    target = previous + 1
    if current not in (previous, target) or target > 2_100_000_000:
        raise SystemExit(f"Conflicting versionCode {current}. Expected {previous} or {target}.")
    if current == previous:
        start, end = CODE.search(source).span(1)
        path.write_bytes((source[:start] + str(target) + source[end:]).encode("utf-8"))
    NOTES.write_bytes((note + "\n").encode("utf-8"))
    print(f"Android versionCode {target}. Updated android/test-notes.txt.")


if __name__ == "__main__":
    main()

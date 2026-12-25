"""Create the isolated 10,000-note vault for measuring Folio's macOS process family."""

import argparse
import os
import shutil
import time
from pathlib import Path


def create_vault(root):
    samples = Path(__file__).resolve().parent / "MemorySamples"
    root.mkdir(parents=True, exist_ok=False)
    for name in ("도표.md", "콜아웃과 코드.md"):
        shutil.copyfile(samples / name, root / name)
    for number in range(100):
        (root / f"보관함-{number:02}").mkdir()
    for index in range(9998):
        title = f"폴더 {index % 100} 기록 {index}"
        paragraph = f"테스트 보관함 {index} 주간 기록과 한글 원문. This is a sample note with a few sentences. \n\n"
        note = root / f"보관함-{index % 100:02}" / f"{index}.md"
        note.write_text(f"# {title}\n\n" + paragraph * 50 + "[[도표]]\n", encoding="utf-8")
        timestamp = 1735700400 + index
        os.utime(note, (timestamp, timestamp))
    earlier = time.time() - 45
    os.utime(root / "콜아웃과 코드.md", (earlier, earlier))
    os.utime(root / "도표.md", None)
    sizes = [note.stat().st_size for note in root.rglob("*.md")]
    print(f"{root} — {len(sizes)} notes, {sum(sizes)} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="New folder outside any real vault")
    args = parser.parse_args()
    try:
        create_vault(args.directory.absolute())
    except FileExistsError:
        parser.error("Choose a new directory. Existing vaults will not be modified.")

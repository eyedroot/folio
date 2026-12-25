"""Checks the translations against the text in the source.

`python3 Scripts/strings.py` reports missing and unused keys and placeholders that do not match.
`python3 Scripts/strings.py --missing ja` prints the keys that Japanese lacks, with the Korean text.
"""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FOLDER = ROOT / "Sources/FolioStrings/Languages"
# Read from the bundle by macOS and not from the source.
PLIST_KEYS = [
    "Folio reads and saves the Markdown notes in the vault you choose.",
    "Folio imports the notes and attachments you choose.",
    "Folio File Selection",
]


def close(text, start):
    """The index after the string literal whose opening quote is at `start`."""
    index = start + 1
    while text[index] != '"':
        if text.startswith("\\(", index):
            depth = 0
            index += 1
            while True:
                if text[index] == '"':
                    index = close(text, index)
                    continue
                depth += (text[index] == "(") - (text[index] == ")")
                index += 1
                if depth == 0:
                    break
        else:
            index += 2 if text[index] == "\\" else 1
    return index + 1


def key(literal):
    result, count, index = "", 0, 0
    while index < len(literal):
        if literal.startswith("\\(", index):
            depth, index, count = 0, index + 1, count + 1
            while True:
                if literal[index] == '"':
                    index = close(literal, index)
                    continue
                depth += (literal[index] == "(") - (literal[index] == ")")
                index += 1
                if depth == 0:
                    break
            result += "{%d}" % count
        else:
            result += literal[index]
            index += 1
    return result


def source_keys():
    keys = dict.fromkeys(PLIST_KEYS)
    for path in sorted((ROOT / "Sources").rglob("*.swift")):
        text = path.read_text()
        for match in re.finditer(r'(?:\bL\(\s*|Swatch\("[^"]*", name: )"', text):
            start = match.end() - 1
            keys[key(text[start + 1 : close(text, start) - 1])] = None
    return list(keys)


def load(code):
    result = {}
    for number, line in enumerate((FOLDER / f"{code}.strings").read_text().splitlines(), 1):
        match = re.fullmatch(r'"((?:[^"\\]|\\.)+)" = "((?:[^"\\]|\\.)+)";', line)
        if not match:
            raise SystemExit(f"{code}.strings:{number}: not a line of the form \"key\" = \"text\";")
        if match[1] in result:
            raise SystemExit(f"{code}.strings:{number}: repeated key {match[1]}")
        result[match[1]] = match[2]
    return result


def main():
    keys = source_keys()
    if "--missing" in sys.argv:
        code = sys.argv[-1]
        have = load(code) if (FOLDER / f"{code}.strings").exists() else {}
        korean = load("ko")
        for item in keys:
            if item not in have:
                print(f'"{item}" = "{korean.get(item, "")}";')
        return 0
    listed = re.search(r"static let codes = \[(.*?)\]", (ROOT / "Sources/FolioStrings/Language.swift").read_text(), re.S)
    codes = set(re.findall(r'"([^"]+)"', listed[1])) - {"en"}
    files = {path.stem for path in FOLDER.glob("*.strings")}
    problems = [f"{code}: no file" for code in sorted(codes - files)]
    problems += [f"{code}: not in Language.codes" for code in sorted(files - codes)]
    for code in sorted(codes & files):
        table = load(code)
        problems += [f"{code}: missing {item}" for item in keys if item not in table]
        problems += [f"{code}: unused {item}" for item in table if item not in set(keys)]
        for item, text in table.items():
            if sorted(re.findall(r"\{\d\}", item)) != sorted(re.findall(r"\{\d\}", text)):
                problems.append(f"{code}: placeholders differ in {item}")
            if item.count("\\n") != text.count("\\n"):
                problems.append(f"{code}: line breaks differ in {item}")
    print("\n".join(problems) or f"{len(keys)} strings in {len(codes) + 1} languages")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

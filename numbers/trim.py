"""Cuts down NeMo's inverse text normalization rules before they are built into the library.

usage: trim.py <NeMo-text-processing folder>. It edits that copy. CHANGES.md says what and why.
"""

import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1]) / "nemo_text_processing/inverse_text_normalization"

# Rule groups that are switched off in each language.
OFF = {
    "en": ["whitelist", "electronic"],
    "es": ["whitelist", "electronic"],
    "fr": ["whitelist", "money", "fraction"],
}


def replace_once(path, old, new):
    text = path.read_text()
    assert text.count(old) == 1, f"{path}: expected one of {old!r}"
    path.write_text(text.replace(old, new))


def keep_lines(path, keep):
    lines = path.read_text().splitlines(keepends=True)
    kept = [line for line in lines if keep(line.rstrip("\n").split("\t"))]
    assert len(kept) < len(lines), f"{path}: nothing to remove"
    path.write_text("".join(kept))


for lang, groups in OFF.items():
    path = root / lang / "taggers/tokenize_and_classify.py"
    text = path.read_text()
    for group in groups:
        # A weight above that of a plain word means the group is never chosen.
        text, count = re.subn(rf"add_weight\({group}_graph, [0-9.]+\)", f"add_weight({group}_graph, 100000)", text)
        assert count == 1, f"{path}: {group}"
    path.write_text(text)

    # Ordinals only when spoken as more than one word: "first" stays, "twenty first" becomes "21st".
    replace_once(
        root / lang / "taggers/ordinal.py",
        "        self.fst = final_graph.optimize()\n",
        "        from nemo_text_processing.text_normalization.en.graph_utils import NEMO_CHAR as ANY\n"
        "        from nemo_text_processing.text_normalization.en.graph_utils import NEMO_NOT_SPACE as LETTER\n"
        '        two_words = pynini.closure(LETTER, 1) + pynini.accep(" ") + pynini.closure(ANY)\n'
        "        self.fst = pynini.compose(two_words, final_graph).optimize()\n",
    )

# Units are kept for percent only: no "5 min" for "cinco minutos", but no "15 por 100" either.
# (file, column that holds the written form)
for name, column in (
    ("en/data/measurements.tsv", 0),
    ("es/data/measures/measurements_singular.tsv", 0),
    ("es/data/measures/measurements_plural.tsv", 0),
    ("fr/data/measurements/measurements.tsv", 1),
):
    keep_lines(root / name, lambda fields: fields[column] == "%")

# "one real issue" must not become "r1 issue".
keep_lines(root / "en/data/currency.tsv", lambda fields: fields != ["r", "real"])
for path in sorted((root / "es/data/money").glob("currency_major_*.tsv")):
    if any(line.split("\t")[0] == "R$" for line in path.read_text().splitlines()):
        keep_lines(path, lambda fields: fields[0] != "R$")

# Spanish read "y una" on its own as 1, so "un perro y una casa" lost its "y".
replace_once(
    root / "es/taggers/cardinal.py",
    'full_graph_ties = (graph_ties | pynutil.insert("0")) + (',
    "full_graph_ties = graph_ties + (",
)

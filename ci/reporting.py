"""Build ODS inputs and validate the staged publication before promotion."""
import csv
import json
import os
import re
from pathlib import Path
import subprocess
import sys
from xml.etree import ElementTree as ET
from zipfile import ZipFile


def prepare(root):
    stats = json.loads((root / "stat_result.json").read_text(encoding="utf-8"))
    if not stats["passed"] or stats["run_id"] != root.name or len(stats["checks"]) != 6:
        raise ValueError("Unverified statistics")
    with (root / "metrics.csv").open("w", newline="", encoding="ascii") as stream:
        writer = csv.writer(stream)
        writer.writerow(["metric", "sas", "python", "reference", "delta", "tolerance", "result"])
        for item in stats["checks"]:
            if not item["passed"]:
                raise ValueError("Failed statistic")
            writer.writerow([item[k] for k in ("metric", "sas", "python", "expected",
                                              "absolute_error", "tolerance")] + ["PASS"])


def normalize_book(path):
    # SAS 9.4 M7 pads single-digit hours with a space, invalid in W3CDTF.
    tmp = path.with_suffix(".tmp")
    with ZipFile(path) as source, ZipFile(tmp, "w") as target:
        for entry in source.infolist():
            data = source.read(entry)
            if entry.filename == "docProps/core.xml":
                data = re.sub(rb"T ([0-9]):", rb"T0\1:", data)
                data = re.sub(rb"<!--.*?-->", b"", data)
                data = re.sub(rb"<(dc:creator|cp:lastModifiedBy)>.*?</\1>", b"", data)
            elif entry.filename.startswith("xl/worksheets/sheet"):
                # Give unpositioned ODS print headers an explicit center section.
                data = re.sub(rb"<oddHeader>(?!&amp;[CLR])", b"<oddHeader>&amp;C", data)
            target.writestr(entry, data)
    tmp.replace(path)


def validate(root):
    draft = root / "draft"
    normalize_book(draft / "performance.xlsx")
    with ZipFile(draft / "performance.xlsx") as book:
        names = [s.get("name") for s in ET.fromstring(book.read("xl/workbook.xml")).findall(".//{*}sheet")]
        if names != ["Overview", "Districts", "Schools", "Quality", "Statistics", "Admissions"] or book.testzip():
            raise ValueError(f"Unexpected workbook: {names}")
        with (root / "data.csv").open(encoding="utf-8-sig") as f:
            schools = list(csv.DictReader(f))
        with (root / "admissions.csv").open(encoding="utf-8-sig") as f:
            admissions = list(csv.DictReader(f))
        if len({r["district_id"] for r in admissions}) != len(admissions):
            raise ValueError("Duplicate district")
        for row in admissions:
            g, s, a, b, n = (int(row[k]) for k in ("graduates", "sat_n", "act_n", "both_n", "tested"))
            if not (0 <= b <= min(s,a) and s+a-b == n <= g and
                    abs(float(row["participation"])-n/g) < 1e-7):
                raise ValueError("Admissions overlap or denominator mismatch")
        counts = [1, len({s["district_id"] for s in schools}), len(schools), 39, 6, len(admissions)]
        for i, total in enumerate(counts, 1):
            sheet = ET.fromstring(book.read(f"xl/worksheets/sheet{i}.xml"))
            if sum(bool(r.findall("{*}c")) for r in sheet.findall(".//{*}row")) != total + 1:
                raise ValueError(f"Unexpected row count for {names[i-1]}")
    pdf = (draft / "executive.pdf").read_bytes()
    if not pdf.startswith(b"%PDF-") or not pdf.rstrip().endswith(b"%%EOF"):
        raise ValueError("Invalid PDF")
    page = draft / "dashboard.html"
    text = page.read_text(encoding="utf-8")
    if "School ID</th>" not in text or text.count("data:image/") < 2 or "</body>" not in text:
        raise ValueError("Missing embedded charts")
    controls = Path(__file__).with_name("dashboard.html").read_text(encoding="utf-8")
    page.write_text(text.replace("</body>", controls + "\n</body>"), encoding="utf-8")


def publish(root, sas):
    prepare(root)
    (root / "draft").mkdir()
    log = root / "reports.log"
    args = [sas, "-sysin", str(Path("reports/50_publish.sas").resolve()),
            "-log", str(log), "-sasuser", str(root / "sasuser"), "-nosplash",
            "-nologo", "-noicon", "-nostatuswin", "-noterminal"]
    (root / "sasuser").mkdir()
    code = subprocess.run(args, creationflags=subprocess.CREATE_NO_WINDOW, timeout=300).returncode
    lines = log.read_text(errors="replace").splitlines()
    if code or any(s.startswith(("ERROR", "WARNING")) for s in lines) or not any(
            s.startswith("NOTE: REPORTS COMPLETE") for s in lines):
        raise ValueError("ODS batch failed. See reports.log")
    if os.getenv("EDU_INJECT") in ("once", "always"):
        raise TimeoutError("Injected interruption after ODS generation")
    validate(root)
    (root / "draft").rename(root / "reports")


if __name__ == "__main__":
    try:
        publish(Path(os.environ["EDU_ROOT"]), sys.argv[1])
    except (TimeoutError, subprocess.TimeoutExpired, BlockingIOError) as exc:
        print("Temporary reporting failure", exc)
        sys.exit(75)

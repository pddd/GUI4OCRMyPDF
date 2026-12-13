import json
import logging
import os
import threading
from enum import Enum

from ocrmypdf import hookimpl

log = logging.getLogger(__name__)
_lock = threading.Lock()


class Progress:
    def __init__(self, *, total=None, desc=None, unit=None, **kwargs):
        self.total = total
        self.current = 0
        self.desc = desc or ""
        self.unit = unit or ""

    def _send(self, kind):
        event = {
            "kind": kind,
            "stage": self.desc,
            "unit": self.unit,
            "current": self.current,
            "total": self.total,
        }
        data = ("@@GUI4OCR " + json.dumps(event) + "\n").encode("utf-8")
        with _lock:
            os.write(2, data)

    def __enter__(self):
        self._send("start")
        return self

    def __exit__(self, exc_type, exc_value, traceback):
        if exc_type is None:
            self._send("end")
        return False

    def update(self, n=1, *, completed=None):
        self.current = completed if completed is not None else self.current + n
        self._send("update")


def _parse_pdf_version(pdf_version) -> tuple[int, int]:
    parts = str(pdf_version).strip().split(".")
    try:
        major = int(parts[0])
        minor = int(parts[1]) if len(parts) > 1 else 0
        return (major, minor)
    except (IndexError, ValueError):
        return (1, 5)


def _max_supported_icc_version(pdfa_part, pdf_version) -> tuple[int, int]:
    part = "".join(ch for ch in str(pdfa_part).strip() if ch.isdigit())[:1]
    if part == "2" or (part == "3" and _parse_pdf_version(pdf_version) >= (1, 7)):
        return (4, 2)
    return (2, 9)


def _has_incompatible_icc_profile(pdf_pages, pdfa_part, pdf_version) -> bool:
    import pikepdf

    max_version = _max_supported_icc_version(pdfa_part, pdf_version)
    for page_file in pdf_pages:
        try:
            with pikepdf.open(page_file) as pdf:
                for obj in pdf.objects:
                    if not isinstance(obj, pikepdf.Stream):
                        continue
                    if obj.get(pikepdf.Name.Subtype) is not None:
                        continue
                    if obj.get(pikepdf.Name.N) not in (1, 3, 4):
                        continue
                    try:
                        data = obj.read_bytes()
                    except Exception:
                        continue
                    if len(data) >= 40 and data[36:40] == b"acsp":
                        icc_version = (data[8], data[9] >> 4)
                        if icc_version > max_version:
                            return True
        except (OSError, pikepdf.PdfError):
            continue
    return False


@hookimpl
def check_options(options):
    if not getattr(options, "quiet", False):
        options.progress_bar = True


@hookimpl
def generate_pdfa(
    pdf_pages,
    pdfmark,
    output_file,
    context,
    pdf_version,
    pdfa_part,
    progressbar_class,
    stop_on_soft_error,
):
    gs_options = getattr(context.options, "ghostscript", context.options)
    strategy = getattr(gs_options, "color_conversion_strategy", None)
    strategy_name = strategy.value if isinstance(strategy, Enum) else str(strategy)
    if strategy_name == "LeaveColorUnchanged" and _has_incompatible_icc_profile(
        pdf_pages, pdfa_part, pdf_version
    ):
        log.info(
            "Converting incompatible ICC profile(s) to RGB for Ghostscript PDF/A conversion"
        )
        gs_options.color_conversion_strategy = (
            type(strategy)("RGB") if isinstance(strategy, Enum) else "RGB"
        )
    return None


@hookimpl
def get_progressbar_class():
    return Progress

import json
import os
import threading

from ocrmypdf import hookimpl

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


@hookimpl
def get_progressbar_class():
    return Progress

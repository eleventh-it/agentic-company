import importlib.util
import os
import re
from collections.abc import Callable
from pathlib import Path
from typing import Any

from fastapi import FastAPI, HTTPException
from fastapi.responses import Response

SCRIPT_NAME_RE = re.compile(r"^[A-Za-z0-9_-]+$")
SCRIPTS_DIR = Path(os.environ.get("SCRIPTS_DIR", "/scripts")).resolve()

app = FastAPI(title="reportlab-service")
_cache: dict[str, tuple[float, Callable[[dict[str, Any]], bytes]]] = {}


def _script_path(name: str) -> Path:
    if not SCRIPT_NAME_RE.fullmatch(name):
        raise HTTPException(status_code=400, detail="Invalid script name")

    candidates = [
        SCRIPTS_DIR / f"{name}.py",
        SCRIPTS_DIR / name / "generate.py",
    ]
    for candidate in candidates:
        path = candidate.resolve()
        if path.is_relative_to(SCRIPTS_DIR) and path.is_file():
            return path

    raise HTTPException(status_code=404, detail=f"Unknown script: {name}")


def _load_generate(name: str) -> Callable[[dict[str, Any]], bytes]:
    path = _script_path(name)
    mtime = path.stat().st_mtime
    cached = _cache.get(name)
    if cached and cached[0] == mtime:
        return cached[1]

    spec = importlib.util.spec_from_file_location(f"pdf_script_{name}", path)
    if spec is None or spec.loader is None:
        raise HTTPException(status_code=500, detail=f"Cannot load script: {name}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    fn = getattr(module, "generate", None)
    if not callable(fn):
        raise HTTPException(
            status_code=500,
            detail=f"{name} must expose generate(params: dict) -> bytes",
        )
    _cache[name] = (mtime, fn)
    return fn


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/scripts")
def list_scripts() -> dict[str, list[str]]:
    names: set[str] = set()
    if SCRIPTS_DIR.is_dir():
        for path in SCRIPTS_DIR.glob("*.py"):
            if path.is_file():
                names.add(path.stem)
        for path in SCRIPTS_DIR.iterdir():
            if path.is_dir() and (path / "generate.py").is_file():
                names.add(path.name)
    return {"scripts": sorted(names)}


@app.post("/pdf/{script_name}")
def render_pdf(script_name: str, params: dict[str, Any]) -> Response:
    generate = _load_generate(script_name)
    try:
        pdf_bytes = generate(params)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc

    if not isinstance(pdf_bytes, (bytes, bytearray)):
        raise HTTPException(status_code=500, detail="generate() must return PDF bytes")

    filename = params.get("filename") or f"{script_name}.pdf"
    if not str(filename).endswith(".pdf"):
        filename = f"{filename}.pdf"
    return Response(
        content=bytes(pdf_bytes),
        media_type="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )

"""Sustituye variables ${NOMBRE} en los manifiestos antes de aplicarlos.

Uso:
    python k8s/scripts/render.py k8s/apps tmp/k8s/apps

Las variables se toman del entorno. Si una variable no esta definida se deja
el texto original, de modo que el error sea visible al aplicar el manifiesto.
"""

from __future__ import annotations

import os
import re
import shutil
import sys
from pathlib import Path

PATRON = re.compile(r"\$\{([A-Za-z_][A-Za-z0-9_]*)\}")
TEXTOS = {".yaml", ".yml", ".json", ".env", ".sh", ".conf"}


def render_texto(texto: str, entorno: dict[str, str] | None = None) -> str:
    valores = os.environ if entorno is None else entorno
    return PATRON.sub(
        lambda match: valores.get(match.group(1), match.group(0)),
        texto,
    )


def render_directorio(origen: Path, destino: Path) -> int:
    if not origen.is_dir():
        raise SystemExit(f"No existe el directorio de origen: {origen}")

    if destino.exists():
        shutil.rmtree(destino)
    destino.mkdir(parents=True)

    procesados = 0
    for archivo in sorted(origen.rglob("*")):
        if archivo.is_dir():
            continue
        salida = destino / archivo.relative_to(origen)
        salida.parent.mkdir(parents=True, exist_ok=True)
        if archivo.suffix.lower() in TEXTOS:
            salida.write_text(
                render_texto(archivo.read_text(encoding="utf-8")),
                encoding="utf-8",
            )
        else:
            shutil.copy2(archivo, salida)
        procesados += 1
    return procesados


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print(__doc__.strip())
        return 2
    total = render_directorio(Path(argv[1]), Path(argv[2]))
    print(f"Manifiestos renderizados: {total} archivos en {argv[2]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))

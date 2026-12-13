"""Convert a SLES-54841 save extracted from a PS2 card to CrashRecomp."""

import argparse
from pathlib import Path
import re
import struct


def convert(source: bytes, template: bytes) -> tuple[bytes, str]:
    if (len(source) != 1617 or source[8:12] != b"\x00\x06\x00\x00"
            or source[60:64] != b"U\x00\x00\x00"
            or source[56:60] != source[1104:1108]):
        raise ValueError("Guardado PS2 incompatible. Se espera SLES-54841, versión 85.")
    if (len(template) != 1509 or template[:4] != struct.pack(">I", 1509)
            or template[64:68] != struct.pack(">I", 83)
            or template[60:64] != template[1128:1132]):
        raise ValueError("La partida de referencia del port debe ser de versión 83.")

    name = source[20:52].split(b"\0", 1)[0].decode("ascii")
    if not re.fullmatch(r"[A-Za-z0-9]{1,5}", name):
        raise ValueError("Nombre de partida incompatible.")

    target = bytearray(template)
    target[16:18] = source[12:14][::-1]
    target[18:24] = source[14:20]
    target[24:56] = name.encode("ascii").ljust(32, b"\0")
    # Header episode index and the identifier repeated in the body.
    target[56:60] = source[52:56][::-1]
    target[60:64] = target[1128:1132] = source[56:60][::-1]

    # Options and progression tables, then the gameplay counters and episode data.
    # Regions whose correspondence is unknown retain the port template's layout.
    for start, stop, destination in (
        (136, 1020, 132),
        (1108, 1424, 1132),
        (1428, 1484, 1452),
    ):
        for offset in range(start, stop, 4):
            output = destination + offset - start
            target[output:output+4] = source[offset:offset+4][::-1]
    # Reset this transient field to the native default. Importing it from PS2
    # can leave Crash unable to move after the opening cinematic.
    target[932:936] = b"\0" * 4
    return bytes(target), name


def make_header(reference: bytes, slot: int, name: str) -> bytes:
    if (len(reference) != 308 or reference[:8] != struct.pack(">II", 1, 1)
            or not re.fullmatch(rb"CrashOTT GameSlot [1-5]", reference[264:306].split(b"\0", 1)[0])):
        raise ValueError("Cabecera de referencia no reconocida.")
    display = f"Slot: {slot}  Name: {name}".encode("utf-16-be")
    filename = f"CrashOTT GameSlot {slot}".encode("ascii")
    return reference[:8] + display.ljust(256, b"\0") + filename.ljust(44, b"\0")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("partida_ps2", type=Path, help="Archivo BESLES-54841-Cn extraído de la tarjeta")
    parser.add_argument("referencia_port", type=Path, help="Archivo interno CrashOTT GameSlot N")
    parser.add_argument("salida", type=Path, help="Nueva carpeta para el paquete convertido")
    parser.add_argument("--ranura", type=int, choices=range(1, 6), default=3)
    args = parser.parse_args()
    source = args.partida_ps2.read_bytes()
    reference = args.referencia_port
    save, name = convert(source, reference.read_bytes())
    header = make_header(
        (reference.parent.parent / (reference.name + ".header")).read_bytes(),
        args.ranura, name,
    )
    slot = f"CrashOTT GameSlot {args.ranura}"
    args.salida.mkdir(parents=True, exist_ok=False)
    folder = args.salida / slot
    folder.mkdir()
    (folder / slot).write_bytes(save)
    (args.salida / (slot + ".header")).write_bytes(header)
    print(f"{name} exportado a {args.salida} en la ranura {args.ranura}")


if __name__ == "__main__":
    main()

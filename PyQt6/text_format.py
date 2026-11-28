"""Plain-text formats, ported from H34TW4V3's iEcosystem TextSnapshot."""

MAX_FILE_BYTES = 16 * 1024 * 1024
BOMS = {"utf-8-sig": b"\xef\xbb\xbf", "utf-16-le": b"\xff\xfe",
        "utf-16-be": b"\xfe\xff"}


def decode_text(data):
    """Return normalized text, encoding (including BOM policy), and line ending."""
    if len(data) > MAX_FILE_BYTES:
        raise ValueError("This file exceeds BunnyPad's 16 MiB editing limit. The file has not been changed.")
    encoding = "utf-8"
    for candidate, bom in BOMS.items():
        if data.startswith(bom):
            encoding = candidate
            data = data[len(bom):]
            break
    codec = "utf-8" if encoding == "utf-8-sig" else encoding
    try:
        text = data.decode(codec)
    except UnicodeDecodeError:
        if encoding != "utf-8":
            raise ValueError("This file is not a supported plain-text document.")
        encoding = "latin-1"
        text = data.decode(encoding)
    # Check decoded NULs, not raw bytes: UTF-16 naturally contains zero bytes.
    if "\0" in text:
        raise ValueError("This file is binary, not a supported plain-text document.")
    # Match TextSnapshot's mixed-ending priority, rather than counting newlines.
    ending = "\r\n" if "\r\n" in text else ("\r" if "\r" in text else "\n")
    return text.replace("\r\n", "\n").replace("\r", "\n"), encoding, ending


def read_text(path):
    """Bound the read even if the file grows while opening it."""
    with open(path, "rb") as stream:
        return decode_text(stream.read(MAX_FILE_BYTES + 1))


def encode_text(text, encoding="utf-8", ending="\n"):
    """Validate and encode fully before any destination is opened for writing."""
    if "\0" in text:
        raise ValueError("This document contains binary NUL characters.")
    codec = "utf-8" if encoding == "utf-8-sig" else encoding
    data = BOMS.get(encoding, b"") + text.replace("\n", ending).encode(codec)
    if len(data) > MAX_FILE_BYTES:
        raise ValueError("This file exceeds BunnyPad's 16 MiB editing limit. The file has not been changed.")
    return data

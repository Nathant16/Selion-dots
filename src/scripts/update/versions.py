import re


STRICT_VERSION_RE = re.compile(r"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:\.(0|[1-9]\d*))?$")
LOOSE_VERSION_RE = re.compile(r"(\d+)\.(\d+)\.(\d+)(?:\.(\d+))?")


def parse_version(raw: str) -> tuple[int, ...]:
    if not isinstance(raw, str):
        raise ValueError(f"invalid version type: {type(raw).__name__}")
    match = STRICT_VERSION_RE.match(raw)
    if not match:
        raise ValueError(f"invalid version: {raw!r}")
    parts = [int(match.group(1)), int(match.group(2)), int(match.group(3))]
    if match.group(4) is not None:
        parts.append(int(match.group(4)))
    return tuple(parts)


def _pad4(ver: tuple[int, ...]) -> tuple[int, int, int, int]:
    return (ver[0], ver[1], ver[2], ver[3] if len(ver) > 3 else 0)


def is_valid_version(raw: str) -> bool:
    try:
        parse_version(raw)
        return True
    except ValueError:
        return False


def compare_versions(a: str, b: str) -> int:
    va = _pad4(parse_version(a))
    vb = _pad4(parse_version(b))
    if va < vb:
        return -1
    if va > vb:
        return 1
    return 0


def is_newer(candidate: str, current: str) -> bool:
    return compare_versions(candidate, current) > 0


def is_at_least(installed: str, required: str) -> bool:
    return compare_versions(installed, required) >= 0


def extract_version(text: str) -> str | None:
    if not isinstance(text, str):
        return None
    match = LOOSE_VERSION_RE.search(text)
    if not match:
        return None
    base = f"{int(match.group(1))}.{int(match.group(2))}.{int(match.group(3))}"
    if match.group(4) is not None:
        return f"{base}.{int(match.group(4))}"
    return base

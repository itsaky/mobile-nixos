"""Writes the U-Boot menu entries matching the extlinux.conf NixOS generated.

U-Boot's own extlinux menu expects a typed entry number, which a phone without
a keyboard cannot provide. bootmenu works with the volume and power keys.
"""
import os
import re
import sys
from dataclasses import dataclass
from pathlib import Path

# CONFIG_SYS_CBSIZE, less the terminating NUL.
MAX_KERNEL_ARGUMENTS = 2047

FIXED_ACTIONS = (
    ("Fastboot mode", "run fastboot"),
    ("Reset device", "reset"),
    ("Power off", "poweroff"),
)

GENERATION_TITLE = re.compile(
    r"NixOS - Configuration (?P<number>\d+)-(?P<name>.+)"
    r" \((?P<date>\S+ \S+) - .*\)"
)


class WriteBootmenuError(Exception):
    """The extlinux configuration cannot be turned into a usable menu."""


@dataclass(frozen=True)
class BootEntry:
    label: str
    title: str


def shorten_title(title: str) -> str:
    """Drop the version, which would wrap on the phone's display."""
    match = GENERATION_TITLE.fullmatch(title)
    if match is None:
        return title
    name = "" if match["name"] == "default" else f" {match['name']}"
    return f"NixOS {match['number']}{name} ({match['date']})"


def parse_entries(conf: str) -> list[BootEntry]:
    """List the boot entries of an extlinux.conf, in file order."""
    entries = []
    label = None
    for line in map(str.strip, conf.splitlines()):
        if line.startswith("LABEL "):
            label = line.removeprefix("LABEL ")
        elif line.startswith("MENU LABEL ") and label is not None:
            title = shorten_title(line.removeprefix("MENU LABEL "))
            entries.append(BootEntry(label, title))
        elif line.startswith("APPEND "):
            length = len(line.removeprefix("APPEND ").encode())
            if length > MAX_KERNEL_ARGUMENTS:
                raise WriteBootmenuError(
                    f"{label}: kernel arguments take {length} bytes, "
                    f"U-Boot keeps {MAX_KERNEL_ARGUMENTS}"
                )
    if not entries:
        raise WriteBootmenuError("extlinux.conf has no boot entries")
    return entries


def render_bootmenu(entries: list[BootEntry]) -> str:
    """Render entries and the fixed actions as text for `env import -t`."""
    generations = [
        (
            entry.title,
            f"setenv pxe_label_override {entry.label}; run boot_nixos; pause",
        )
        for entry in entries
    ]
    return "".join(
        f"bootmenu_{index}={title}={command}\n"
        for index, (title, command) in enumerate([*generations, *FIXED_ACTIONS])
    )


def write_bootmenu(boot_dir: Path) -> None:
    """Replace extlinux/bootmenu.env under boot_dir in a single step."""
    extlinux = boot_dir / "extlinux"
    menu = render_bootmenu(parse_entries((extlinux / "extlinux.conf").read_text()))
    temporary = extlinux / "bootmenu.env.tmp"
    with temporary.open("w") as file:
        file.write(menu)
        file.flush()
        os.fsync(file.fileno())
    os.replace(temporary, extlinux / "bootmenu.env")


if __name__ == "__main__":
    try:
        write_bootmenu(Path(sys.argv[1]))
    except WriteBootmenuError as error:
        sys.exit(f"write-bootmenu: {error}")

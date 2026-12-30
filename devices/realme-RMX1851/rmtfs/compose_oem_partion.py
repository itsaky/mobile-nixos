"""Build the /oppo/oem_partion file the RMX1851 modem asks rmtfs for.

Follows stock vendor/bin/rmt_storage (realme RMX1851, F.06):
  oppo_init_rfversion_by_modemtype  picks the board name,
  init_oem_partition_exp            finds the board entry (dynamic NV redirects
                                    APAC to EVT for the APAC SAR tables),
  oppo_nv_client_thread             lays out header, NV blobs and trailer,
  get_emmcID                        fills the 4-byte ID from the SoC serial on
                                    project 18621.
The PCBA block, serial/software version strings and IMEISV SVN stay empty: on
this phone stock rmt_storage leaves them empty too (no valid PCBA record, and
the properties they come from are unset).
"""
import argparse
import struct

SECTOR_SIZE = 512
HEADER_MAGIC = 0x5A
HEADER_SIZE = 16
TRAILER_SIZE = 400
TRAILER_ID_AT = 392
MAX_FILE_SIZE = 1024 * 1024
ENTRY_COUNT_AT = 0x18
ENTRY_TABLE_AT = 0x1C
ENTRY_SIZE = 16
PCB_VERSION_APAC_MIN = 24

# rmt_storage's rf_version_str_exp table at vaddr 0xddc4, 30 bytes per name
BOARD_IDS = {
    "W_G_L_18621": 12,
    "W_G_L_18621_EVT": 14,
    "W_G_L_18621_APAC": 17,
}

DYNAMIC_NV_REDIRECTS = {
    "W_G_L_18621_APAC": "W_G_L_18621_EVT",
}


class ComposeOemPartitionError(Exception):
    """The inputs do not describe a board this composer knows how to serve."""


def select_board(project: str, operator: str, pcb_version: int, regionmark: str) -> str:
    """Return the board name stock rmt_storage derives from the project info."""
    if project != "18621" or operator != "31":
        raise ComposeOemPartitionError(
            f"only project 18621 with operator 31 is supported, got {project}/{operator}")
    if pcb_version < PCB_VERSION_APAC_MIN:
        return "W_G_L_18621"
    if regionmark == "IN":
        return "W_G_L_18621_EVT"
    return "W_G_L_18621_APAC"


def find_entry(partition: bytes, board: str) -> bytes:
    """Return the NV blob stored for `board` in an OPPO NV backup partition."""
    wanted = BOARD_IDS[board]
    (count,) = struct.unpack_from("<I", partition, ENTRY_COUNT_AT)
    for i in range(count):
        start, board_id, size, _ = struct.unpack_from(
            "<IIII", partition, ENTRY_TABLE_AT + ENTRY_SIZE * i)
        if board_id != wanted:
            continue
        begin = start * SECTOR_SIZE
        if not size or size > MAX_FILE_SIZE or begin + size > len(partition):
            raise ComposeOemPartitionError(f"bad entry for {board}: start={start} size={size}")
        return partition[begin:begin + size]
    raise ComposeOemPartitionError(f"no entry for {board} (id {wanted})")


def compose(dynamic_nv: bytes, static_nv: bytes, soc_serial: bytes) -> bytes:
    """Lay out the file exactly as stock rmt_storage serves it."""
    header = struct.pack("<IIII", HEADER_MAGIC, len(dynamic_nv), len(static_nv), TRAILER_SIZE)
    trailer = bytearray(TRAILER_SIZE)
    struct.pack_into("<I", trailer, 0, HEADER_SIZE + len(dynamic_nv) + len(static_nv))
    trailer[TRAILER_ID_AT:TRAILER_ID_AT + 4] = soc_serial[:4].ljust(4, b"\0")

    out = header + dynamic_nv + static_nv + bytes(trailer)
    if len(out) > MAX_FILE_SIZE:
        raise ComposeOemPartitionError(f"file too large: {len(out)}")
    return out


def compose_from_partitions(dynamic_partition: bytes, static_partition: bytes, board: str,
                            soc_serial: bytes) -> bytes:
    """Pick the board's NV blobs from both backup partitions and lay them out."""
    dynamic_board = DYNAMIC_NV_REDIRECTS.get(board, board)
    dynamic_nv = find_entry(dynamic_partition, dynamic_board)
    static_nv = find_entry(static_partition, board)
    return compose(dynamic_nv, static_nv, soc_serial)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--dyn", required=True, help="oppodycnvbk partition or image")
    p.add_argument("--sta", required=True, help="oppostanvbk partition or image")
    p.add_argument("--project", required=True, help="prjName, e.g. 18621")
    p.add_argument("--operator", required=True, help="operatorName, e.g. 31")
    p.add_argument("--pcb-version", required=True, type=int, help="pcbVersion, e.g. 40")
    p.add_argument("--regionmark", default="", help="ro.vendor.oplus.regionmark, empty if unset")
    p.add_argument("--soc-serial", default="/sys/devices/soc0/serial_number")
    p.add_argument("--out", required=True)
    a = p.parse_args()

    board = select_board(a.project, a.operator, a.pcb_version, a.regionmark)
    with open(a.dyn, "rb") as f:
        dynamic_partition = f.read()
    with open(a.sta, "rb") as f:
        static_partition = f.read()
    with open(a.soc_serial, "rb") as f:
        soc_serial = f.read(4)

    data = compose_from_partitions(dynamic_partition, static_partition, board, soc_serial)
    with open(a.out, "wb") as f:
        f.write(data)
    print(f"{a.out}: {len(data)} bytes, board {board}")


if __name__ == "__main__":
    main()

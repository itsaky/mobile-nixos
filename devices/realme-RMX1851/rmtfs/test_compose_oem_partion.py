"""Checks the composer against the layout stock rmt_storage serves to the modem."""
import struct
import unittest

from compose_oem_partion import (
    ComposeOemPartitionError,
    compose_from_partitions,
    find_entry,
    select_board,
)


def nv_partition(blobs: dict[int, bytes]) -> bytes:
    """Build an OPPO NV backup partition holding one blob per board id."""
    table = bytearray(512)
    struct.pack_into("<I", table, 0x18, len(blobs))
    data = bytearray()
    sector = 1
    for i, (board_id, blob) in enumerate(blobs.items()):
        struct.pack_into("<IIII", table, 0x1C + 16 * i, sector, board_id, len(blob), 0)
        padded = blob.ljust(-(-len(blob) // 512) * 512, b"\0")
        data += padded
        sector += len(padded) // 512
    return bytes(table + data)


DYNAMIC = nv_partition({12: b"dyn-plain", 14: b"dyn-evt", 17: b"dyn-apac"})
STATIC = nv_partition({12: b"sta-plain", 14: b"sta-evt", 17: b"sta-apac"})
SOC_SERIAL = b"1234567890\n"


class SelectBoardTest(unittest.TestCase):
    def test_early_pcb_revisions_use_the_plain_board(self):
        self.assertEqual(select_board("18621", "31", 23, ""), "W_G_L_18621")

    def test_later_pcb_revisions_use_apac_by_default(self):
        self.assertEqual(select_board("18621", "31", 24, ""), "W_G_L_18621_APAC")

    def test_indian_region_mark_uses_evt(self):
        self.assertEqual(select_board("18621", "31", 40, "IN"), "W_G_L_18621_EVT")

    def test_other_operators_are_refused(self):
        with self.assertRaises(ComposeOemPartitionError):
            select_board("18621", "30", 40, "")

    def test_other_projects_are_refused(self):
        with self.assertRaises(ComposeOemPartitionError):
            select_board("18623", "31", 40, "")


class FindEntryTest(unittest.TestCase):
    def test_returns_the_blob_stored_for_the_board(self):
        self.assertEqual(find_entry(STATIC, "W_G_L_18621_EVT"), b"sta-evt")

    def test_missing_board_is_an_error(self):
        with self.assertRaises(ComposeOemPartitionError):
            find_entry(nv_partition({12: b"x"}), "W_G_L_18621_APAC")

    def test_entry_past_the_partition_end_is_an_error(self):
        broken = bytearray(nv_partition({17: b"x"}))
        struct.pack_into("<I", broken, 0x1C, 99)
        with self.assertRaises(ComposeOemPartitionError):
            find_entry(bytes(broken), "W_G_L_18621_APAC")


class ComposeTest(unittest.TestCase):
    def compose_apac(self) -> bytes:
        return compose_from_partitions(DYNAMIC, STATIC, "W_G_L_18621_APAC", SOC_SERIAL)

    def test_apac_takes_dynamic_nv_from_evt_and_static_nv_from_apac(self):
        out = self.compose_apac()
        self.assertEqual(out[16:16 + 7], b"dyn-evt")
        self.assertEqual(out[16 + 7:16 + 7 + 8], b"sta-apac")

    def test_evt_takes_both_sections_from_evt(self):
        out = compose_from_partitions(DYNAMIC, STATIC, "W_G_L_18621_EVT", SOC_SERIAL)
        self.assertEqual(out[16:16 + 14], b"dyn-evtsta-evt")

    def test_header_holds_magic_and_section_sizes(self):
        self.assertEqual(struct.unpack_from("<IIII", self.compose_apac(), 0), (0x5A, 7, 8, 400))

    def test_trailer_starts_with_the_offset_of_the_trailer(self):
        out = self.compose_apac()
        self.assertEqual(struct.unpack_from("<I", out, 16 + 7 + 8)[0], 16 + 7 + 8)

    def test_trailer_carries_the_first_four_bytes_of_the_soc_serial(self):
        trailer = self.compose_apac()[16 + 7 + 8:]
        self.assertEqual(trailer[392:396], b"1234")

    def test_rest_of_the_trailer_stays_empty(self):
        trailer = self.compose_apac()[16 + 7 + 8:]
        self.assertEqual(len(trailer), 400)
        self.assertFalse(any(trailer[4:392]) or any(trailer[396:]))

    def test_short_soc_serial_is_zero_padded(self):
        out = compose_from_partitions(DYNAMIC, STATIC, "W_G_L_18621_APAC", b"12")
        self.assertEqual(out[16 + 7 + 8 + 392:16 + 7 + 8 + 396], b"12\0\0")


if __name__ == "__main__":
    unittest.main()

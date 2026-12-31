"""Checks that a packed U-Boot image has the layout the RMX1851 bootloader accepts."""
import struct
import sys
import zlib
from pathlib import Path

PAGE_SIZE = 4096
GZIP_WINDOW_BITS = 31


def check_bootimg(image: bytes, nodtb: bytes, dtb: bytes) -> None:
    """Raise AssertionError unless image holds gzipped nodtb followed by dtb."""
    assert image[:8] == b"ANDROID!", "bad magic"
    kernel_size, kernel_addr, ramdisk_size = struct.unpack_from("<3I", image, 8)
    tags_addr, page_size = struct.unpack_from("<2I", image, 32)
    layout = (kernel_addr, ramdisk_size, tags_addr, page_size)
    assert layout == (0x8000, 0, 0x100, PAGE_SIZE), f"unexpected header: {layout}"

    payload = image[PAGE_SIZE : PAGE_SIZE + kernel_size]
    stream = zlib.decompressobj(GZIP_WINDOW_BITS)
    assert stream.decompress(payload) == nodtb, "payload is not u-boot-nodtb.bin"
    assert stream.unused_data == dtb, "device tree is not appended to the payload"


if __name__ == "__main__":
    check_bootimg(*(Path(path).read_bytes() for path in sys.argv[1:4]))

#!/usr/bin/env python3
"""Control interface for HS80 RGB Wireless — query info and try sidetone."""

import hid
import sys

VENDOR_ID = 0x1B1C
PRODUCT_ID = 0x0A6B

def open_control():
    """Open the 0xFF42:0x0001 interface (responds to commands)."""
    for d in hid.enumerate(VENDOR_ID, PRODUCT_ID):
        if d['usage_page'] == 0xFF42 and d['usage'] == 0x0001:
            h = hid.device()
            h.open_path(d['path'])
            h.set_nonblocking(False)
            return h
    raise RuntimeError("HS80 control interface not found")

def send(h, cmd, label=""):
    """Send command, return response."""
    buf = [0x00] * 65
    for i, b in enumerate(cmd):
        buf[i + 1] = b
    h.write(buf)
    resp = h.read(64, timeout_ms=500)
    if resp:
        hex_str = ' '.join(f'{b:02x}' for b in resp[:20])
        print(f"  {label}: {hex_str}")
    else:
        print(f"  {label}: no response")
    return resp

def main():
    h = open_control()
    try:
        print("=== HS80 RGB Wireless Info ===\n")

        # Firmware
        resp = send(h, [0x02, 0x09, 0x02, 0x13], "Firmware")
        if resp:
            print(f"    → v{resp[4]}.{resp[5]}.{resp[6]}\n")

        # Battery
        resp = send(h, [0x02, 0x09, 0x02, 0x0f], "Battery")
        if resp and len(resp) > 5:
            raw = resp[4] | (resp[5] << 8)
            pct = raw / 10
            print(f"    → {pct}% (raw: {raw})\n")

        # Mic status
        resp = send(h, [0x02, 0x09, 0x02, 0xa6], "Mic status")
        if resp:
            status = "muted" if resp[4] == 1 else "unmuted" if resp[4] == 0 else f"unknown ({resp[4]})"
            print(f"    → {status}\n")

        # Try sidetone
        if len(sys.argv) > 1 and sys.argv[1] == 'sidetone':
            level = int(sys.argv[2]) if len(sys.argv) > 2 else 50
            value = level * 10
            lo = value & 0xFF
            hi = (value >> 8) & 0xFF
            print(f"=== Trying sidetone = {level}% ===\n")
            send(h, [0x02, 0x09, 0x01, 0x46, 0x00], "Sidetone mode")
            send(h, [0x02, 0x09, 0x01, 0x47, 0x00, lo, hi], "Sidetone value")
            print("\n    Do you hear yourself in the headset?")

        # Try EQ query
        if len(sys.argv) > 1 and sys.argv[1] == 'eq':
            print("=== Trying EQ queries ===\n")
            # Try various known EQ-related command bytes
            for cmd_byte in [0x30, 0x31, 0x32, 0x40, 0x41, 0x42, 0x43, 0x44, 0x45]:
                send(h, [0x02, 0x09, 0x02, cmd_byte], f"Query 0x{cmd_byte:02x}")

        if len(sys.argv) == 1:
            print("Commands:")
            print("  python3 hs80_control.py sidetone [0-100]")
            print("  python3 hs80_control.py eq")

    finally:
        h.close()

if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""Test mic mute events in software mode vs hardware mode."""
import hid
import time
import sys

VENDOR_ID = 0x1B1C
PRODUCT_ID = 0x0A6B
EP = 0x09

def open_control():
    for d in hid.enumerate(VENDOR_ID, PRODUCT_ID):
        if d['usage_page'] == 0xFF42 and d['usage'] == 0x0001:
            h = hid.device()
            h.open_path(d['path'])
            h.set_nonblocking(False)
            return h
    return None

def send(h, cmd):
    buf = [0x00] * 65
    for i, b in enumerate(cmd):
        buf[i + 1] = b
    h.write(buf)
    return h.read(64, timeout_ms=300)

def set_mode(h, software=True):
    mode = 0x02 if software else 0x01
    send(h, [0x02, EP, 0x01, 0x03, 0x00, mode])
    print(f"Mode: {'software' if software else 'hardware'}")

def monitor_all():
    """Open ALL interfaces and monitor."""
    devices = hid.enumerate(VENDOR_ID, PRODUCT_ID)
    handles = []
    for d in devices:
        try:
            h = hid.device()
            h.open_path(d['path'])
            h.set_nonblocking(True)
            handles.append((h, d))
            print(f"  Opened: page=0x{d['usage_page']:04X} usage=0x{d['usage']:04X} iface={d['interface_number']}")
        except Exception as e:
            print(f"  Failed: page=0x{d['usage_page']:04X} — {e}")
    return handles

def run_monitor(handles, duration=15):
    print(f"\nMonitoring for {duration}s — flip the mic!\n")
    start = time.time()
    while time.time() - start < duration:
        for h, d in handles:
            data = h.read(64)
            if data:
                hex_str = ' '.join(f'{b:02x}' for b in data)
                page = d['usage_page']
                print(f"  [0x{page:04X} iface={d['interface_number']}] ({len(data):2d} bytes): {hex_str}")
        time.sleep(0.005)
    print("\nDone.")

# Main
print("=== Opening control interface ===")
ctrl = open_control()
if not ctrl:
    print("Control interface not found!")
    sys.exit(1)

mode = sys.argv[1] if len(sys.argv) > 1 else "software"

if mode == "software":
    set_mode(ctrl, software=True)
elif mode == "hardware":
    set_mode(ctrl, software=False)
else:
    print("Current mode (no change)")

ctrl.close()
time.sleep(0.3)

print("\n=== Opening all interfaces for monitoring ===")
handles = monitor_all()
run_monitor(handles)

for h, _ in handles:
    h.close()

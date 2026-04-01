#!/usr/bin/env python3
"""Monitor all HID interfaces on the Corsair HS80 RGB Wireless receiver."""

import hid
import time
import sys

VENDOR_ID = 0x1B1C
PRODUCT_ID = 0x0A6B

def list_interfaces():
    """List all HID interfaces for the HS80."""
    devices = hid.enumerate(VENDOR_ID, PRODUCT_ID)
    print(f"Found {len(devices)} HID interface(s) for HS80:\n")
    for i, d in enumerate(devices):
        print(f"  [{i}] usage_page=0x{d['usage_page']:04X} usage=0x{d['usage']:04X} "
              f"interface={d['interface_number']} path={d['path']}")
    return devices

def monitor(device_info, timeout_ms=100):
    """Open a device and read input reports."""
    h = hid.device()
    h.open_path(device_info['path'])
    h.set_nonblocking(False)
    page = device_info['usage_page']
    iface = device_info['interface_number']
    print(f"\nMonitoring usage_page=0x{page:04X} interface={iface} ...")
    print("Press the volume wheel, rotate it, mute/unmute — watching for events.")
    print("Press Ctrl+C to stop.\n")
    try:
        while True:
            data = h.read(64, timeout_ms=timeout_ms)
            if data:
                hex_str = ' '.join(f'{b:02x}' for b in data)
                print(f"  [0x{page:04X} iface={iface}] ({len(data):2d} bytes): {hex_str}")
    except KeyboardInterrupt:
        pass
    finally:
        h.close()

def monitor_all():
    """Monitor all interfaces simultaneously using non-blocking reads."""
    devices = list_interfaces()
    if not devices:
        print("No HS80 found! Is the dongle plugged in?")
        sys.exit(1)

    handles = []
    for d in devices:
        try:
            h = hid.device()
            h.open_path(d['path'])
            h.set_nonblocking(True)
            handles.append((h, d))
        except Exception as e:
            print(f"  Could not open interface {d['interface_number']} "
                  f"(0x{d['usage_page']:04X}): {e}")

    print(f"\nMonitoring {len(handles)} interface(s) — do things on the headset!")
    print("Rotate volume, press the wheel, mute/unmute, etc.")
    print("Press Ctrl+C to stop.\n")

    try:
        while True:
            for h, d in handles:
                data = h.read(64)
                if data:
                    hex_str = ' '.join(f'{b:02x}' for b in data)
                    page = d['usage_page']
                    iface = d['interface_number']
                    print(f"  [0x{page:04X} iface={iface}] ({len(data):2d} bytes): {hex_str}")
            time.sleep(0.005)  # 5ms poll
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        for h, _ in handles:
            h.close()

if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == '--list':
        list_interfaces()
    else:
        monitor_all()

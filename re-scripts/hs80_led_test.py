#!/usr/bin/env python3
"""Test LED control on HS80 — what commands actually change the light?"""
import hid
import time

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

def send(h, cmd, label=""):
    buf = [0x00] * 65
    for i, b in enumerate(cmd):
        buf[i + 1] = b
    h.write(buf)
    resp = h.read(64, timeout_ms=300)
    if resp:
        hex_str = ' '.join(f'{b:02x}' for b in resp[:16])
        print(f"  {label}: {hex_str}")
    else:
        print(f"  {label}: no response")
    return resp

h = open_control()
if not h:
    print("Not found!")
    exit(1)

# Enter software mode
send(h, [0x02, EP, 0x01, 0x03, 0x00, 0x02], "Software mode")

print("\n=== Testing LED commands ===\n")

# Open LED endpoint
send(h, [0x02, EP, 0x0d, 0x00, 0x01], "Open LED endpoint")

# Test: set all zones to green
print("\n--- GREEN (all zones) ---")
buf = [0x02, EP, 0x06, 0x00]
for zone in range(3):
    buf += [0x00, 0xFF, 0x00]  # R=0, G=255, B=0
send(h, buf, "Green")
print("Is the light green? (3s)")
time.sleep(3)

# Test: set all zones to blue
print("\n--- BLUE (all zones) ---")
buf = [0x02, EP, 0x06, 0x00]
for zone in range(3):
    buf += [0x00, 0x00, 0xFF]
send(h, buf, "Blue")
print("Is the light blue? (3s)")
time.sleep(3)

# Test: set all zones to white
print("\n--- WHITE (all zones) ---")
buf = [0x02, EP, 0x06, 0x00]
for zone in range(3):
    buf += [0xFF, 0xFF, 0xFF]
send(h, buf, "White")
print("Is the light white? (3s)")
time.sleep(3)

# Test: set all zones to red
print("\n--- RED (all zones) ---")
buf = [0x02, EP, 0x06, 0x00]
for zone in range(3):
    buf += [0xFF, 0x00, 0x00]
send(h, buf, "Red")
print("Is the light red? (3s)")
time.sleep(3)

# Test: off
print("\n--- OFF (all zones) ---")
buf = [0x02, EP, 0x06, 0x00]
for zone in range(3):
    buf += [0x00, 0x00, 0x00]
send(h, buf, "Off")
print("Is the light off? (3s)")
time.sleep(3)

print("\nDone!")
h.close()

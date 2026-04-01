#!/usr/bin/env python3
"""Test each LED zone individually to find which is the mic light."""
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

def send(h, cmd):
    buf = [0x00] * 65
    for i, b in enumerate(cmd):
        buf[i + 1] = b
    h.write(buf)
    return h.read(64, timeout_ms=300)

def write_color(h, logo=(0,0,0), indicator=(0,0,0), mic=(0,0,0)):
    """Write interleaved color data per OpenLinkHub protocol."""
    # Color data: [LogoR, IndicatorR, MicR, LogoG, IndicatorG, MicG, LogoB, IndicatorB, MicB]
    color_data = [
        logo[0], indicator[0], mic[0],
        logo[1], indicator[1], mic[1],
        logo[2], indicator[2], mic[2],
    ]
    # Build buffer: length header (uint16 LE) + 2 padding + color data
    buffer = [0x09, 0x00, 0x00, 0x00] + color_data
    # Build full packet
    cmd = [0x02, EP, 0x06, 0x00] + buffer
    send(h, cmd)

h = open_control()
if not h:
    print("Not found!")
    exit(1)

# Software mode
send(h, [0x02, EP, 0x01, 0x03, 0x00, 0x02])
# Open LED endpoint
send(h, [0x02, EP, 0x0d, 0x00, 0x01])

print("=== Zone test: which light is which? ===\n")

print("Zone 0 (Logo) = RED — look which light turns on")
write_color(h, logo=(255,0,0), indicator=(0,0,0), mic=(0,0,0))
time.sleep(4)

print("Zone 1 (Indicator) = GREEN — look which light turns on")
write_color(h, logo=(0,0,0), indicator=(0,255,0), mic=(0,0,0))
time.sleep(4)

print("Zone 2 (Mic) = BLUE — look which light turns on")
write_color(h, logo=(0,0,0), indicator=(0,0,0), mic=(0,0,255))
time.sleep(4)

print("ALL zones = WHITE")
write_color(h, logo=(255,255,255), indicator=(255,255,255), mic=(255,255,255))
time.sleep(4)

print("All OFF")
write_color(h, logo=(0,0,0), indicator=(0,0,0), mic=(0,0,0))

print("\nDone! Which zones lit up and where?")
h.close()

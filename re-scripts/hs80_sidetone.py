#!/usr/bin/env python3
"""HS80 sidetone control via macOS CoreAudio PlayThrough scope."""
import ctypes
import struct
import sys

ca = ctypes.cdll.LoadLibrary('/System/Library/Frameworks/CoreAudio.framework/CoreAudio')
cf = ctypes.cdll.LoadLibrary('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation')
cf.CFStringGetCStringPtr.restype = ctypes.c_char_p
cf.CFStringGetCStringPtr.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
cf.CFRelease.argtypes = [ctypes.c_void_p]

AudioObjectID = ctypes.c_uint32

class PropAddr(ctypes.Structure):
    _fields_ = [('sel', ctypes.c_uint32), ('scope', ctypes.c_uint32), ('elem', ctypes.c_uint32)]

# Scopes
GLOBAL = 0x676C6F62
INPUT = 0x696E7074
OUTPUT = 0x6F757470
PLAYTHROUGH = 0x70747275

# Selectors
DEVICES = 0x64657623
NAME = 0x6C6E616D
VOL_SCALAR = 0x766F6C73
VOL_DB = 0x766F6C64
MUTE = 0x6D757465
VOL_RANGE_DB = 0x76646223

def get_prop(obj, sel, scope, elem, size=256):
    addr = PropAddr(sel, scope, elem)
    sz = ctypes.c_uint32(size)
    buf = ctypes.create_string_buffer(size)
    err = ca.AudioObjectGetPropertyData(obj, ctypes.byref(addr), 0, None, ctypes.byref(sz), buf)
    return (buf.raw[:sz.value], 0) if err == 0 else (None, err)

def get_prop_size(obj, sel, scope, elem):
    addr = PropAddr(sel, scope, elem)
    sz = ctypes.c_uint32(0)
    ca.AudioObjectGetPropertyDataSize(obj, ctypes.byref(addr), 0, None, ctypes.byref(sz))
    return sz.value

def has(obj, sel, scope, elem):
    return ca.AudioObjectHasProperty(obj, ctypes.byref(PropAddr(sel, scope, elem)))

def set_prop(obj, sel, scope, elem, data):
    addr = PropAddr(sel, scope, elem)
    buf = ctypes.create_string_buffer(data)
    return ca.AudioObjectSetPropertyData(obj, ctypes.byref(addr), 0, None, len(data), buf)

def get_name(obj):
    addr = PropAddr(NAME, GLOBAL, 0)
    sz = ctypes.c_uint32(8)
    cfstr = ctypes.c_void_p()
    err = ca.AudioObjectGetPropertyData(obj, ctypes.byref(addr), 0, None, ctypes.byref(sz), ctypes.byref(cfstr))
    if err or not cfstr.value:
        return None
    ptr = cf.CFStringGetCStringPtr(cfstr, 0x08000100)
    r = ptr.decode() if ptr else None
    cf.CFRelease(cfstr)
    return r

def get_devices():
    sz = get_prop_size(1, DEVICES, GLOBAL, 0)
    data, _ = get_prop(1, DEVICES, GLOBAL, 0, sz)
    return struct.unpack(f'<{sz//4}I', data) if data else []

def find_hs80():
    """Find HS80 devices, return list of (id, name) with PlayThrough support."""
    results = []
    for did in get_devices():
        name = get_name(did)
        if name and 'HS80' in name:
            # Check if this device has PlayThrough controls
            if has(did, MUTE, PLAYTHROUGH, 0) or has(did, VOL_SCALAR, PLAYTHROUGH, 0):
                results.append((did, name))
    return results

def show_status(did, name):
    print(f"\n  {name} (ID={did}):")
    for elem in range(4):
        info = []
        if has(did, MUTE, PLAYTHROUGH, elem):
            data, err = get_prop(did, MUTE, PLAYTHROUGH, elem, 4)
            if err == 0:
                info.append(f"mute={'MUTED' if struct.unpack('<I', data)[0] else 'off'}")
        if has(did, VOL_SCALAR, PLAYTHROUGH, elem):
            data, err = get_prop(did, VOL_SCALAR, PLAYTHROUGH, elem, 4)
            if err == 0:
                vol = struct.unpack('<f', data)[0]
                info.append(f"vol={vol*100:.0f}%")
        if has(did, VOL_DB, PLAYTHROUGH, elem):
            data, err = get_prop(did, VOL_DB, PLAYTHROUGH, elem, 4)
            if err == 0:
                db = struct.unpack('<f', data)[0]
                info.append(f"({db:.1f}dB)")
        if info:
            print(f"    ch{elem}: {' '.join(info)}")

def main():
    devs = find_hs80()
    if not devs:
        print("No HS80 with PlayThrough found!")
        return

    print("=== HS80 Sidetone Status ===")
    for did, name in devs:
        show_status(did, name)

    if len(sys.argv) < 2:
        print("\nUsage:")
        print("  python3 hs80_sidetone_final.py on [0-100]  # enable sidetone")
        print("  python3 hs80_sidetone_final.py off          # disable sidetone")
        return

    action = sys.argv[1]
    for did, name in devs:
        if action == 'on':
            level = int(sys.argv[2]) if len(sys.argv) > 2 else 50
            scalar = level / 100.0
            print(f"\n>>> Enabling sidetone on {name} at {level}%")
            err = set_prop(did, MUTE, PLAYTHROUGH, 0, struct.pack('<I', 0))
            print(f"    Unmute: {'OK' if err == 0 else f'err={err}'}")
            if has(did, VOL_SCALAR, PLAYTHROUGH, 0):
                err = set_prop(did, VOL_SCALAR, PLAYTHROUGH, 0, struct.pack('<f', scalar))
                print(f"    Volume (scalar): {'OK' if err == 0 else f'err={err}'}")
            elif has(did, VOL_DB, PLAYTHROUGH, 0):
                # Map 0-100% to dB range. Get range first.
                data, e = get_prop(did, VOL_RANGE_DB, PLAYTHROUGH, 0, 8)
                if e == 0 and len(data) >= 8:
                    mn, mx = struct.unpack('<ff', data[:8])
                else:
                    mn, mx = -46.0, 0.0  # sensible defaults
                db = mn + (mx - mn) * scalar
                print(f"    Range: {mn:.1f}dB to {mx:.1f}dB, setting {db:.1f}dB")
                err = set_prop(did, VOL_DB, PLAYTHROUGH, 0, struct.pack('<f', db))
                print(f"    Volume (dB): {'OK' if err == 0 else f'err={err}'}")

        elif action == 'off':
            print(f"\n>>> Disabling sidetone on {name}")
            err = set_prop(did, MUTE, PLAYTHROUGH, 0, struct.pack('<I', 1))
            print(f"    Mute: {'OK' if err == 0 else f'err={err}'}")

    # Show updated status
    print("\n=== Updated Status ===")
    for did, name in devs:
        show_status(did, name)

if __name__ == '__main__':
    main()

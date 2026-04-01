#!/usr/bin/env python3
"""Control HS80 sidetone via macOS CoreAudio HAL API."""
import ctypes
import ctypes.util
import struct
import sys

# Load CoreAudio framework
ca = ctypes.cdll.LoadLibrary('/System/Library/Frameworks/CoreAudio.framework/CoreAudio')

# Types
AudioObjectID = ctypes.c_uint32
AudioObjectPropertySelector = ctypes.c_uint32
AudioObjectPropertyScope = ctypes.c_uint32
AudioObjectPropertyElement = ctypes.c_uint32
OSStatus = ctypes.c_int32

class AudioObjectPropertyAddress(ctypes.Structure):
    _fields_ = [
        ('mSelector', AudioObjectPropertySelector),
        ('mScope', AudioObjectPropertyScope),
        ('mElement', AudioObjectPropertyElement),
    ]

# Constants
kAudioObjectSystemObject = 1
kAudioHardwarePropertyDevices = 0x64657623  # 'dev#'
kAudioObjectPropertyName = 0x6C6E616D      # 'lnam'
kAudioDevicePropertyDeviceUID = 0x75696420  # 'uid '
kAudioObjectPropertyScopeGlobal = 0x676C6F62  # 'glob'
kAudioObjectPropertyScopeInput = 0x696E7074   # 'inpt'
kAudioObjectPropertyScopeOutput = 0x6F757470  # 'outp'
kAudioObjectPropertyScopePlayThrough = 0x70747275  # 'ptru'
kAudioObjectPropertyElementMain = 0
kAudioDevicePropertyStreams = 0x73746D23    # 'stm#'
kAudioObjectPropertyOwnedObjects = 0x6F776E64  # 'ownd'
kAudioObjectPropertyClass = 0x636C6173     # 'clas'
kAudioDevicePropertyVolumeScalar = 0x766F6C73  # 'vols'
kAudioDevicePropertyMute = 0x6D757465      # 'mute'
kAudioDevicePropertyVolumeDecibels = 0x766F6C64  # 'vold'
kAudioDevicePropertyVolumeRangeDecibels = 0x76646223  # 'vdb#'

# CoreFoundation for string handling
cf = ctypes.cdll.LoadLibrary('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation')
cf.CFStringGetCStringPtr.restype = ctypes.c_char_p
cf.CFStringGetCStringPtr.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
cf.CFRelease.argtypes = [ctypes.c_void_p]

def get_property(obj_id, selector, scope, element, buf_size=256):
    addr = AudioObjectPropertyAddress(selector, scope, element)
    size = ctypes.c_uint32(buf_size)
    buf = ctypes.create_string_buffer(buf_size)
    err = ca.AudioObjectGetPropertyData(obj_id, ctypes.byref(addr), 0, None, ctypes.byref(size), buf)
    if err != 0:
        return None, err
    return buf.raw[:size.value], 0

def get_property_size(obj_id, selector, scope, element):
    addr = AudioObjectPropertyAddress(selector, scope, element)
    size = ctypes.c_uint32(0)
    err = ca.AudioObjectGetPropertyDataSize(obj_id, ctypes.byref(addr), 0, None, ctypes.byref(size))
    if err != 0:
        return 0
    return size.value

def has_property(obj_id, selector, scope, element):
    addr = AudioObjectPropertyAddress(selector, scope, element)
    return ca.AudioObjectHasProperty(obj_id, ctypes.byref(addr))

def set_float_property(obj_id, selector, scope, element, value):
    addr = AudioObjectPropertyAddress(selector, scope, element)
    val = ctypes.c_float(value)
    size = ctypes.c_uint32(4)
    err = ca.AudioObjectSetPropertyData(obj_id, ctypes.byref(addr), 0, None, size, ctypes.byref(val))
    return err

def set_int_property(obj_id, selector, scope, element, value):
    addr = AudioObjectPropertyAddress(selector, scope, element)
    val = ctypes.c_uint32(value)
    size = ctypes.c_uint32(4)
    err = ca.AudioObjectSetPropertyData(obj_id, ctypes.byref(addr), 0, None, size, ctypes.byref(val))
    return err

def get_string_property(obj_id, selector, scope=kAudioObjectPropertyScopeGlobal, element=0):
    addr = AudioObjectPropertyAddress(selector, scope, element)
    size = ctypes.c_uint32(ctypes.sizeof(ctypes.c_void_p))
    cfstr = ctypes.c_void_p()
    err = ca.AudioObjectGetPropertyData(obj_id, ctypes.byref(addr), 0, None, ctypes.byref(size), ctypes.byref(cfstr))
    if err != 0 or not cfstr.value:
        return None
    ptr = cf.CFStringGetCStringPtr(cfstr, 0x08000100)  # kCFStringEncodingUTF8
    result = ptr.decode('utf-8') if ptr else None
    cf.CFRelease(cfstr)
    return result

def get_devices():
    size = get_property_size(kAudioObjectSystemObject, kAudioHardwarePropertyDevices,
                            kAudioObjectPropertyScopeGlobal, 0)
    if size == 0:
        return []
    data, err = get_property(kAudioObjectSystemObject, kAudioHardwarePropertyDevices,
                            kAudioObjectPropertyScopeGlobal, 0, size)
    if err != 0:
        return []
    count = size // 4
    return struct.unpack(f'<{count}I', data)

def main():
    devices = get_devices()
    hs80_devices = []

    for dev_id in devices:
        name = get_string_property(dev_id, kAudioObjectPropertyName)
        if name and 'HS80' in name:
            hs80_devices.append((dev_id, name))

    if not hs80_devices:
        print("No HS80 audio devices found!")
        return

    for dev_id, name in hs80_devices:
        print(f"\n{'='*60}")
        print(f"Device: {name} (ID={dev_id})")
        print(f"{'='*60}")

        # Check PlayThrough (sidetone) scope
        for scope, scope_name in [
            (kAudioObjectPropertyScopeInput, "Input"),
            (kAudioObjectPropertyScopeOutput, "Output"),
            (kAudioObjectPropertyScopePlayThrough, "PlayThrough (sidetone)"),
        ]:
            # Check volume
            has_vol = has_property(dev_id, kAudioDevicePropertyVolumeScalar, scope, 0)
            has_mute = has_property(dev_id, kAudioDevicePropertyMute, scope, 0)

            if not has_vol and not has_mute:
                # Try element 1 (channel 1)
                has_vol = has_property(dev_id, kAudioDevicePropertyVolumeScalar, scope, 1)
                has_mute = has_property(dev_id, kAudioDevicePropertyMute, scope, 1)

            if has_vol or has_mute:
                print(f"\n  [{scope_name}]")

                for elem in range(3):  # main + 2 channels
                    if has_property(dev_id, kAudioDevicePropertyVolumeScalar, scope, elem):
                        data, err = get_property(dev_id, kAudioDevicePropertyVolumeScalar, scope, elem, 4)
                        if err == 0:
                            vol = struct.unpack('<f', data)[0]
                            print(f"    Element {elem} volume: {vol:.3f} ({vol*100:.1f}%)")

                    if has_property(dev_id, kAudioDevicePropertyMute, scope, elem):
                        data, err = get_property(dev_id, kAudioDevicePropertyMute, scope, elem, 4)
                        if err == 0:
                            muted = struct.unpack('<I', data)[0]
                            print(f"    Element {elem} mute: {'MUTED' if muted else 'unmuted'}")

    # Set sidetone if requested
    if len(sys.argv) > 1:
        action = sys.argv[1]
        # Use the first HS80 device found
        dev_id = hs80_devices[0][0]
        scope = kAudioObjectPropertyScopePlayThrough

        if action == 'on':
            level = float(sys.argv[2]) / 100.0 if len(sys.argv) > 2 else 0.5
            print(f"\n>>> Enabling sidetone at {level*100:.0f}%")
            err = set_int_property(dev_id, kAudioDevicePropertyMute, scope, 0, 0)
            print(f"    Unmute: {'OK' if err == 0 else f'err={err}'}")
            err = set_float_property(dev_id, kAudioDevicePropertyVolumeScalar, scope, 0, level)
            print(f"    Volume: {'OK' if err == 0 else f'err={err}'}")

        elif action == 'off':
            print(f"\n>>> Muting sidetone")
            err = set_int_property(dev_id, kAudioDevicePropertyMute, scope, 0, 1)
            print(f"    Mute: {'OK' if err == 0 else f'err={err}'}")

if __name__ == '__main__':
    main()

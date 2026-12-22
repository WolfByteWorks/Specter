import CoreAudio

/// Whether a Bluetooth audio device is connected, as the sound output or not. True when Core Audio
/// can't say, so a speaker is never left to fall asleep because of a failed lookup.
func bluetoothAudioConnected() -> Bool {
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                             mScope: kAudioObjectPropertyScopeGlobal,
                                             mElement: kAudioObjectPropertyElementMain)
    let system = AudioObjectID(kAudioObjectSystemObject)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return true }
    var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr else { return true }

    address.mSelector = kAudioDevicePropertyTransportType
    return devices.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).contains { device in
        var transport: UInt32 = 0
        var transportSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &transportSize, &transport) == noErr else { return true }
        return transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
    }
}

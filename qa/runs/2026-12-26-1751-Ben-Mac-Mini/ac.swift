import CoreAudio
import Foundation
let sys = AudioObjectID(kAudioObjectSystemObject)
func addr(_ s: AudioObjectPropertySelector, _ sc: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ e: UInt32 = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress { .init(mSelector: s, mScope: sc, mElement: e) }
func str(_ id: AudioObjectID, _ s: AudioObjectPropertySelector) -> String { var a = addr(s); var r: Unmanaged<CFString>?; var z = UInt32(MemoryLayout<Unmanaged<CFString>?>.size); return AudioObjectGetPropertyData(id, &a, 0, nil, &z, &r) == noErr ? (r!.takeRetainedValue() as String) : "?" }
func u32(_ id: AudioObjectID, _ a0: AudioObjectPropertyAddress) -> UInt32? { var a = a0; var v: UInt32 = 0; var z = UInt32(4); return AudioObjectGetPropertyData(id, &a, 0, nil, &z, &v) == noErr ? v : nil }
func devs() -> [AudioObjectID] { var a = addr(kAudioHardwarePropertyDevices); var z: UInt32 = 0; AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &z); var ids = [AudioObjectID](repeating: 0, count: Int(z)/4); AudioObjectGetPropertyData(sys, &a, 0, nil, &z, &ids); return ids }
func hasStreams(_ id: AudioObjectID, _ sc: AudioObjectPropertyScope) -> Bool { var a = addr(kAudioDevicePropertyStreams, sc); var z: UInt32 = 0; return AudioObjectGetPropertyDataSize(id, &a, 0, nil, &z) == noErr && z > 0 }
func def(_ s: AudioObjectPropertySelector) -> AudioObjectID { u32(sys, addr(s)) ?? 0 }
func find(_ uid: String) -> AudioObjectID? { devs().first { str($0, kAudioDevicePropertyDeviceUID) == uid } }
func setDef(_ s: AudioObjectPropertySelector, _ id: AudioObjectID) -> Bool { var a = addr(s); var v = id; return AudioObjectSetPropertyData(sys, &a, 0, nil, 4, &v) == noErr }
func vol(_ id: AudioObjectID) -> Float? { for e in [UInt32(0),1] { var a = addr(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, e); var v: Float32 = 0; var z = UInt32(4); if AudioObjectGetPropertyData(id, &a, 0, nil, &z, &v) == noErr { return v } }; return nil }
func mute(_ id: AudioObjectID) -> UInt32? { for e in [UInt32(0),1] { if let v = u32(id, addr(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, e)) { return v } }; return nil }
func setF(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ val: Float32) { for e in [UInt32(0),1,2] { var a = addr(s, kAudioDevicePropertyScopeOutput, e); var v = val; AudioObjectSetPropertyData(id, &a, 0, nil, 4, &v) } }
func setU(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ val: UInt32) { for e in [UInt32(0),1] { var a = addr(s, kAudioDevicePropertyScopeOutput, e); var v = val; AudioObjectSetPropertyData(id, &a, 0, nil, 4, &v) } }
let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "list" {
case "list":
  let o = def(kAudioHardwarePropertyDefaultOutputDevice), i = def(kAudioHardwarePropertyDefaultInputDevice)
  for d in devs() { let run = u32(d, addr(kAudioDevicePropertyDeviceIsRunningSomewhere)) ?? 0
    print("\(d)\t\(str(d, kAudioDevicePropertyDeviceUID))\t\(str(d, kAudioObjectPropertyName))\tin=\(hasStreams(d, kAudioDevicePropertyScopeInput)) out=\(hasStreams(d, kAudioDevicePropertyScopeOutput)) running=\(run) vol=\(vol(d).map{String($0)} ?? "-") mute=\(mute(d).map{String($0)} ?? "-")\(d==o ? " [DEFAULT OUT]":"")\(d==i ? " [DEFAULT IN]":"")") }
case "out": print("\(str(def(kAudioHardwarePropertyDefaultOutputDevice), kAudioDevicePropertyDeviceUID))")
case "in": print("\(str(def(kAudioHardwarePropertyDefaultInputDevice), kAudioDevicePropertyDeviceUID))")
case "setout": print(find(args[2]).map { setDef(kAudioHardwarePropertyDefaultOutputDevice, $0) } ?? false)
case "setin": print(find(args[2]).map { setDef(kAudioHardwarePropertyDefaultInputDevice, $0) } ?? false)
case "vol": let d = def(kAudioHardwarePropertyDefaultOutputDevice); if args.count > 2 { setF(d, kAudioDevicePropertyVolumeScalar, Float32(args[2])!) }; print(vol(d) ?? -1, mute(d) ?? 9)
case "mute": let d = def(kAudioHardwarePropertyDefaultOutputDevice); setU(d, kAudioDevicePropertyMute, UInt32(args[2])!); print(mute(d) ?? 9)
case "watch": // print default output changes with ms timestamps for N seconds
  let n = Double(args[2])!; let t0 = Date(); var last = ""
  while Date().timeIntervalSince(t0) < n { let u = str(def(kAudioHardwarePropertyDefaultOutputDevice), kAudioDevicePropertyDeviceUID); if u != last { print(String(format: "%6.0f ms  %@", Date().timeIntervalSince(t0)*1000, u)); last = u }; usleep(10000) }
case "hold": // keep a device running (silent IOProc) for N seconds, like a remote session streaming
  guard let d = find(args[2]) else { print("no dev"); exit(1) }
  var pid: AudioDeviceIOProcID?
  let st = AudioDeviceCreateIOProcIDWithBlock(&pid, d, nil) { _, _, _, outData, _ in
    let abl = UnsafeMutableAudioBufferListPointer(outData); for b in abl { if let p = b.mData { memset(p, 0, Int(b.mDataByteSize)) } } }
  print("create=\(st) start=\(AudioDeviceStart(d, pid))"); fflush(stdout)
  usleep(UInt32(Double(args[3])! * 1_000_000)); AudioDeviceStop(d, pid); AudioDeviceDestroyIOProcID(d, pid!); print("hold ended")
default: print("?")
}

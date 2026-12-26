import CoreAudio
import Foundation
var fires = 0
let dev = AudioObjectID(99)
var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
func setVol(_ v: Float32) { var v = v; for e: UInt32 in [0,1,2] { var x = a; x.mElement = e; _ = AudioObjectSetPropertyData(dev, &x, 0, nil, 4, &v) } }
func spin() { RunLoop.main.run(until: Date().addingTimeInterval(0.6)) }
var stored: AudioObjectPropertyListenerBlock?
func attach() { let b: AudioObjectPropertyListenerBlock = { _, _ in fires += 1 }; stored = b; _ = AudioObjectAddPropertyListenerBlock(dev, &a, DispatchQueue.main, b) }
func detach() { if let b = stored { _ = AudioObjectRemovePropertyListenerBlock(dev, &a, DispatchQueue.main, b); stored = nil } }
attach(); fires = 0; setVol(0.6); spin(); print("attached once:", fires)
detach(); fires = 0; setVol(0.65); spin(); print("after detach:", fires)
attach(); detach(); attach(); fires = 0; setVol(0.6); spin(); print("attach,detach,attach:", fires)
detach(); setVol(0.70983946); spin()

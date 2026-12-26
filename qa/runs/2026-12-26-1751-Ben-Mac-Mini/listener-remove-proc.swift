import CoreAudio
import Foundation
var fires = 0
let dev = AudioObjectID(99)
var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
func setVol(_ v: Float32) { var v = v; for e: UInt32 in [0,1,2] { var x = a; x.mElement = e; _ = AudioObjectSetPropertyData(dev, &x, 0, nil, 4, &v) } }
func spin() { RunLoop.main.run(until: Date().addingTimeInterval(0.6)) }
let proc: AudioObjectPropertyListenerProc = { _, _, _, _ in DispatchQueue.main.async { fires += 1 }; return noErr }
func attach() { _ = AudioObjectAddPropertyListener(dev, &a, proc, nil) }
func detach() { _ = AudioObjectRemovePropertyListener(dev, &a, proc, nil) }
attach(); fires = 0; setVol(0.6); spin(); print("proc attached once:", fires)
detach(); fires = 0; setVol(0.65); spin(); print("proc after detach:", fires)
attach(); detach(); attach(); fires = 0; setVol(0.6); spin(); print("proc attach,detach,attach:", fires)
detach(); setVol(0.70983946); spin()

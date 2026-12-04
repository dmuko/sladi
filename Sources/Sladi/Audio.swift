import AVFoundation

/// Pelin kirjoittamat tavoitearvot (pääsäie). Äänisäie lukee ne.
struct SynthTargets {
    var rpm: Float = 900
    var throttle: Float = 0
    var screech: Float = 0
    var gravel: Float = 0
    var rumble: Float = 0
    var master: Float = 0
    var cylinders: Float = 4
    var impact: Float = 0
}

/// Vain äänisäikeen käyttämä tila.
struct SynthDSP {
    var sr: Float = 48000
    var rpm: Float = 900
    var thr: Float = 0
    var scr: Float = 0
    var grav: Float = 0
    var rum: Float = 0
    var master: Float = 0
    var phase: Float = 0
    var sub: Float = 0
    var lfo: Float = 0
    var noise: UInt32 = 0x1234_5678
    var lp1: Float = 0
    var lp2: Float = 0
    var sqPhase: Float = 0
    var sqJit: Float = 0
    var bLow: Float = 0
    var bBand: Float = 0
    var gLow: Float = 0
    var impEnv: Float = 0
    var impPhase: Float = 0
    var rumPhase: Float = 0
}

@inline(__always) private func white(_ s: inout UInt32) -> Float {
    s ^= s << 13; s ^= s >> 17; s ^= s << 5
    return Float(s) / Float(UInt32.max) * 2 - 1
}

private func synth(_ tp: UnsafeMutablePointer<SynthTargets>, _ dp: UnsafeMutablePointer<SynthDSP>,
                   _ out: UnsafeMutablePointer<Float>, _ n: Int) {
    let t = tp.pointee
    var d = dp.pointee
    if t.impact > 0 {
        d.impEnv = max(d.impEnv, min(1, t.impact))
        d.impPhase = 0
        tp.pointee.impact = 0
    }
    let sr = d.sr
    let twoPi: Float = 2 * .pi
    let impDecay = expf(-14 / sr)
    for i in 0..<n {
        d.rpm += (t.rpm - d.rpm) * 0.004
        d.thr += (t.throttle - d.thr) * 0.002
        d.scr += (t.screech - d.scr) * 0.0012
        d.grav += (t.gravel - d.grav) * 0.001
        d.rum += (t.rumble - d.rum) * 0.002
        d.master += (t.master - d.master) * 0.0005

        // Moottori: sytytystaajuuden harmoniset + palamiskohina
        let fire = d.rpm / 60 * t.cylinders * 0.5
        d.phase += fire / sr
        if d.phase >= 1 { d.phase -= 1 }
        d.sub += fire * 0.5 / sr
        if d.sub >= 1 { d.sub -= 1 }
        let ph = d.phase * twoPi
        var e = sinf(ph) + 0.55 * sinf(2 * ph) + 0.38 * sinf(3 * ph) + 0.22 * sinf(4 * ph) + 0.12 * sinf(6 * ph)
        e += (t.cylinders > 6 ? 0.7 : 0.25) * sinf(d.sub * twoPi)
        let wn = white(&d.noise)
        e += wn * (0.15 + 0.55 * d.thr) * max(0, sinf(ph))
        let cutoff = 260 + 2400 * d.thr + 0.22 * d.rpm
        let a = min(1, twoPi * cutoff / sr)
        d.lp1 += (e - d.lp1) * a
        d.lp2 += (d.lp1 - d.lp2) * a
        var mix = d.lp2 * (0.09 + 0.13 * d.thr)

        // Renkaiden vinkuna: tonaalinen + kaistanpäästetty kohina
        if d.scr > 0.001 {
            d.lfo += 7 / sr
            if d.lfo >= 1 { d.lfo -= 1 }
            d.sqJit += (wn * 60 - d.sqJit) * 0.002
            let f = 930 + 70 * sinf(d.lfo * twoPi) + d.sqJit
            d.sqPhase += f / sr
            if d.sqPhase >= 1 { d.sqPhase -= 1 }
            let tone = sinf(d.sqPhase * twoPi) + 0.35 * sinf(d.sqPhase * twoPi * 2.01)
            let fc = 2 * sinf(.pi * 1500 / sr)
            d.bLow += fc * d.bBand
            let high = wn - d.bLow - 0.15 * d.bBand
            d.bBand += fc * high
            mix += (tone * 0.10 + d.bBand * 0.05) * d.scr
        }
        // Sora/nurmi/lumi
        d.gLow += (wn - d.gLow) * 0.08
        mix += d.gLow * d.grav * 0.22
        // Reunakivet
        if d.rum > 0.001 {
            d.rumPhase += 34 / sr
            if d.rumPhase >= 1 { d.rumPhase -= 1 }
            mix += (d.rumPhase < 0.5 ? 1 : -1) * d.rum * 0.05
        }
        // Törmäys
        if d.impEnv > 0.001 {
            d.impPhase += 52 / sr
            mix += (sinf(d.impPhase * twoPi) * 0.6 + wn * 0.3) * d.impEnv * 0.6
            d.impEnv *= impDecay
        }
        let x = mix * d.master * 1.6
        out[i] = x / (1 + abs(x))
    }
    dp.pointee = d
}

private func makeRenderBlock(_ tp: UnsafeMutablePointer<SynthTargets>, _ dp: UnsafeMutablePointer<SynthDSP>) -> AVAudioSourceNodeRenderBlock {
    return { _, _, frameCount, abl in
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        let n = Int(frameCount)
        guard buffers.count > 0, let out = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
        synth(tp, dp, out, n)
        if buffers.count > 1 {
            for b in 1..<buffers.count {
                if let o = buffers[b].mData?.assumingMemoryBound(to: Float.self) { o.update(from: out, count: n) }
            }
        }
        return noErr
    }
}

/// Proseduraalinen ääni – ei äänitiedostoja.
final class Sound {
    static let shared = Sound()
    private let engine = AVAudioEngine()
    private let targets: UnsafeMutablePointer<SynthTargets>
    private let dsp: UnsafeMutablePointer<SynthDSP>
    private(set) var running = false

    private init() {
        targets = .allocate(capacity: 1)
        targets.initialize(to: SynthTargets())
        dsp = .allocate(capacity: 1)
        dsp.initialize(to: SynthDSP())
        var sr = engine.outputNode.outputFormat(forBus: 0).sampleRate
        if sr <= 0 { sr = 48000 }
        dsp.pointee.sr = Float(sr)
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) else { return }
        let node = AVAudioSourceNode(format: fmt, renderBlock: makeRenderBlock(targets, dsp))
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: fmt)
        engine.mainMixerNode.outputVolume = 0.9
        do {
            try engine.start()
            running = true
        } catch {
            NSLog("Sladi: ääni ei käytössä (\(error))")
        }
    }

    func set(rpm: Double, throttle: Double, screech: Double, gravel: Double, rumble: Double, cylinders: Int, master: Double) {
        targets.pointee.rpm = Float(rpm)
        targets.pointee.throttle = Float(throttle)
        targets.pointee.screech = Float(clamp(screech, 0, 1))
        targets.pointee.gravel = Float(clamp(gravel, 0, 1))
        targets.pointee.rumble = Float(clamp(rumble, 0, 1))
        targets.pointee.cylinders = Float(cylinders)
        targets.pointee.master = Float(master)
    }

    func mute() { targets.pointee.master = 0 }

    func impact(_ strength: Double) {
        targets.pointee.impact = Float(clamp(strength, 0, 1))
    }
}

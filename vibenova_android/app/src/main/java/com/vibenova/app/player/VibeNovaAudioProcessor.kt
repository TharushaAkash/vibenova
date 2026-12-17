package com.vibenova.app.player

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tanh

/**
 * Studio-grade real-time Media3 PCM [AudioProcessor] providing:
 * 1. **Standard Binaural 8D Spatial Audio:**
 *    - Smooth equal-power 360° ("Round your head") or 180° ("Ear to ear") orbit
 *    - **Interaural Time Difference (ITD)** (~0.55 ms micro-delay to far ear)
 *    - **Head-Shadow Low-Pass Filter** on the far ear (natural psychoacoustic 8D standard!)
 *    - Rear-hemisphere distance attenuation + smooth stereo room tail
 *    - Optional **Bass in the middle** (<125 Hz centered sub-bass anchor)
 * 2. **Real-Time PCM DSP Effects (works on EVERY Android device regardless of OEM AudioEffect):**
 *    - True Low-Shelf **Bass Boost** (0..12 dB)
 *    - True High-Shelf **Treble / Clarity** (-6..+12 dB)
 *    - Independent Lush **Stereo Reverb** & **Concert Hall**
 *    - Warm Analog **Tube Drive** (`tanh` soft saturation)
 *    - Mid/Side **Stereo Width** & **3D Surround**
 *    - **Vocal Boost**, **Karaoke (Vocal Reducer)**, **Lo-Fi Vinyl**, **Night Normalizer**
 * 3. **True Real-Time Sub-Bass Beat Metering** (`liveBassPunch: 0f..1f`) for cover art pulse!
 */
@UnstableApi
class VibeNovaAudioProcessor : BaseAudioProcessor() {

    companion object {
        @Volatile var dspEnabled: Boolean = false
        @Volatile var spatial8dEnabled: Boolean = false
        @Volatile var spatial8dDepth: Float = 0.0f // 0..1
        @Volatile var spatial8dTurnSeconds: Float = 10.0f // 2..20
        @Volatile var earToEarPath: Boolean = false
        @Volatile var roomSize: Float = 0.45f // 0..1
        @Volatile var riseAndFall: Float = 0.0f // 0..1
        @Volatile var bassInMiddle: Boolean = true

        // Real PCM DSP parameters
        @Volatile var pcmBassBoostDb: Float = 0.0f // 0..12 dB
        @Volatile var pcmTrebleDb: Float = 0.0f // -6..12 dB
        @Volatile var pcmReverb: Float = 0.0f // 0..1
        @Volatile var pcmDrive: Float = 0.0f // 0..1
        @Volatile var pcmStereoWidth: Float = 0.0f // 0..1 (adds width on top of 1.0)
        @Volatile var vocalBoost: Boolean = false
        @Volatile var karaokeMode: Boolean = false
        @Volatile var loFiMode: Boolean = false
        @Volatile var nightCompressor: Boolean = false
        @Volatile var concertHall: Boolean = false
        @Volatile var surround3d: Boolean = false

        val liveBassPunch = AtomicReference(0f)
    }

    private var phaseRad: Double = 0.0
    private var lpLeft: Double = 0.0
    private var lpRight: Double = 0.0
    private var trebLpL: Double = 0.0
    private var trebLpR: Double = 0.0
    private var shadowLp: Double = 0.0
    private var lofiLpL: Double = 0.0
    private var lofiLpR: Double = 0.0
    private var compEnv: Double = 0.15
    private var slowBassBaseline: Double = 0.05
    private var smoothPunch: Double = 0.0

    // ITD micro-delay ring buffer (~1.5ms capacity at 48kHz)
    private val itdSize = 128
    private val itdBuf = DoubleArray(itdSize)
    private var itdIdx = 0

    // Dual stereo Schroeder comb reverb buffers (lush natural stereo tail)
    private val revLenL1 = 1687
    private val revLenR1 = 2053
    private val revLenL2 = 2741
    private val revLenR2 = 3187
    private val revBufL1 = DoubleArray(revLenL1)
    private val revBufR1 = DoubleArray(revLenR1)
    private val revBufL2 = DoubleArray(revLenL2)
    private val revBufR2 = DoubleArray(revLenR2)
    private var revIdxL1 = 0
    private var revIdxR1 = 0
    private var revIdxL2 = 0
    private var revIdxR2 = 0

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT) {
            return AudioProcessor.AudioFormat.NOT_SET
        }
        return inputAudioFormat
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        val remaining = inputBuffer.remaining()
        if (remaining == 0) return

        val channels = inputAudioFormat.channelCount.coerceAtLeast(1)
        val sampleRate = inputAudioFormat.sampleRate.coerceAtLeast(8000)
        val output = replaceOutputBuffer(remaining)

        val active = dspEnabled && channels == 2
        val do8d = active && spatial8dEnabled && spatial8dDepth > 0.01f
        val depth = spatial8dDepth.coerceIn(0f, 1f).toDouble()
        val turnSec = spatial8dTurnSeconds.coerceIn(2f, 20f).toDouble()
        val phaseStep = (2.0 * PI) / (turnSec * sampleRate)
        val keepCenterBass = bassInMiddle
        val riseAmt = riseAndFall.coerceIn(0f, 1f).toDouble()

        val bassGain = if (active) (pcmBassBoostDb.coerceIn(0f, 12f) / 10.0) else 0.0
        val trebleGain = if (active) (pcmTrebleDb.coerceIn(-6f, 12f) / 12.0) else 0.0
        val driveAmt = if (active) pcmDrive.coerceIn(0f, 1f).toDouble() else 0.0
        val widthBoost = if (active) (pcmStereoWidth.coerceIn(0f, 1f).toDouble() + if (surround3d) 0.45 else 0.0) else 0.0
        val effectiveReverb = if (active) {
            maxOf(
                pcmReverb.coerceIn(0f, 1f).toDouble(),
                if (concertHall) 0.62 else 0.0,
                if (do8d) roomSize.coerceIn(0f, 1f).toDouble() * 0.42 * depth else 0.0,
            )
        } else {
            0.0
        }
        val revFeedback = (0.36 + effectiveReverb * 0.34).coerceIn(0.32, 0.72)

        val doVocal = active && vocalBoost
        val doKaraoke = active && karaokeMode
        val doLofi = active && loFiMode
        val doNight = active && nightCompressor

        // Filter coefficients
        val lpAlpha = (2.0 * PI * 125.0 / sampleRate).coerceIn(0.002, 0.22)
        val trebAlpha = (2.0 * PI * 3800.0 / sampleRate).coerceIn(0.05, 0.75)
        val shadowAlpha = (2.0 * PI * 1800.0 / sampleRate).coerceIn(0.05, 0.55)
        val lofiAlpha = (2.0 * PI * 3200.0 / sampleRate).coerceIn(0.05, 0.55)
        val maxItdSamples = (sampleRate * 0.00055 * depth).toInt().coerceIn(0, 44)

        var bassEnergySum = 0.0
        var bassFrames = 0

        if (channels == 2) {
            while (inputBuffer.remaining() >= 4) {
                val rawL = inputBuffer.short.toDouble()
                val rawR = inputBuffer.short.toDouble()

                // Sub-bass low-pass filter (always active for beat metering & bass-in-middle)
                lpLeft += lpAlpha * (rawL - lpLeft)
                lpRight += lpAlpha * (rawR - lpRight)
                val subMono = (lpLeft + lpRight) * 0.5
                val subNorm = subMono / 32768.0
                bassEnergySum += subNorm * subNorm
                bassFrames++

                if (!active) {
                    output.putShort(rawL.toInt().toShort())
                    output.putShort(rawR.toInt().toShort())
                    continue
                }

                var outL = rawL
                var outR = rawR

                // 1. Standard Binaural 8D Spatial Orbit (ITD + Head-Shadow LPF + Constant-Power Pan)
                if (do8d) {
                    phaseRad += phaseStep
                    if (phaseRad >= 2.0 * PI) phaseRad -= 2.0 * PI

                    val pan = sin(phaseRad) // -1 (left) .. +1 (right)
                    val midHighL = if (keepCenterBass) outL - lpLeft else outL
                    val midHighR = if (keepCenterBass) outR - lpRight else outR
                    val pointSource = (midHighL + midHighR) * 0.56

                    // ITD micro-delay for far ear
                    itdBuf[itdIdx] = pointSource
                    val delaySamples = (abs(pan) * maxItdSamples).toInt()
                    val delayed = itdBuf[(itdIdx - delaySamples + itdSize) % itdSize]
                    itdIdx = (itdIdx + 1) % itdSize

                    // Head-shadow low-pass on far ear (muffles highs naturally around the head!)
                    shadowLp += shadowAlpha * (delayed - shadowLp)
                    val farEarSig = delayed * (1.0 - 0.55 * abs(pan)) + shadowLp * (0.55 * abs(pan))

                    val sigL = if (pan <= 0.0) pointSource else farEarSig
                    val sigR = if (pan >= 0.0) pointSource else farEarSig

                    // Smooth equal-power pan law (clean, standard 8D without jarring volume drops)
                    val panAngle = ((pan * depth * 0.90 + 1.0) * 0.5) * (PI * 0.5)
                    val gainL = cos(panAngle) * 1.18
                    val gainR = sin(panAngle) * 1.18

                    val backFactor = if (!earToEarPath) {
                        val rear = (1.0 - cos(phaseRad)) * 0.5
                        1.0 - rear * 0.22 * depth
                    } else {
                        1.0
                    }
                    val riseFactor = 1.0 + sin(phaseRad * 2.0) * 0.10 * riseAmt

                    val wetL = sigL * gainL * backFactor * riseFactor
                    val wetR = sigR * gainR * backFactor * riseFactor
                    val dryMix = 1.0 - depth
                    outL = midHighL * dryMix + wetL * depth
                    outR = midHighR * dryMix + wetR * depth

                    if (keepCenterBass) {
                        outL += subMono * 0.94
                        outR += subMono * 0.94
                    }
                }

                // 2. Mid/Side Matrix: Stereo Width, 3D Surround, Vocal Boost, Karaoke
                if (widthBoost > 0.01 || doVocal || doKaraoke) {
                    var mid = (outL + outR) * 0.5
                    var side = (outL - outR) * 0.5
                    if (widthBoost > 0.01) {
                        side *= (1.0 + widthBoost * 0.85)
                    }
                    if (doVocal) {
                        mid *= 1.24
                        side *= 0.86
                    }
                    if (doKaraoke) {
                        // Attenuate center vocals while keeping sub-bass intact
                        mid = subMono * 0.85 + (mid - subMono) * 0.16
                        side *= 1.22
                    }
                    outL = mid + side
                    outR = mid - side
                }

                // 3. True PCM Low-Shelf Bass Boost (<125 Hz)
                if (bassGain > 0.01) {
                    outL += lpLeft * bassGain * 0.95
                    outR += lpRight * bassGain * 0.95
                }

                // 4. True PCM High-Shelf Treble / Clarity (>3.8 kHz)
                if (abs(trebleGain) > 0.01) {
                    trebLpL += trebAlpha * (outL - trebLpL)
                    trebLpR += trebAlpha * (outR - trebLpR)
                    val highL = outL - trebLpL
                    val highR = outR - trebLpR
                    outL += highL * trebleGain * 0.75
                    outR += highR * trebleGain * 0.75
                }

                // 5. Lo-Fi Vintage Vinyl Filter (warm 3.2 kHz rolloff + subtle warmth)
                if (doLofi) {
                    lofiLpL += lofiAlpha * (outL - lofiLpL)
                    lofiLpR += lofiAlpha * (outR - lofiLpR)
                    outL = lofiLpL * 0.92
                    outR = lofiLpR * 0.92
                }

                // 6. Lush Independent Stereo Reverb / Concert Hall
                if (effectiveReverb > 0.01) {
                    val rL1 = revBufL1[revIdxL1]
                    val rR1 = revBufR1[revIdxR1]
                    val rL2 = revBufL2[revIdxL2]
                    val rR2 = revBufR2[revIdxR2]

                    revBufL1[revIdxL1] = outL * 0.45 + rR1 * revFeedback
                    revBufR1[revIdxR1] = outR * 0.45 + rL1 * revFeedback
                    revBufL2[revIdxL2] = outL * 0.35 + rR2 * (revFeedback * 0.88)
                    revBufR2[revIdxR2] = outR * 0.35 + rL2 * (revFeedback * 0.88)

                    revIdxL1 = (revIdxL1 + 1) % revLenL1
                    revIdxR1 = (revIdxR1 + 1) % revLenR1
                    revIdxL2 = (revIdxL2 + 1) % revLenL2
                    revIdxR2 = (revIdxR2 + 1) % revLenR2

                    val revMix = effectiveReverb * 0.42
                    outL += (rL1 + rL2) * 0.5 * revMix
                    outR += (rR1 + rR2) * 0.5 * revMix
                }

                // 7. Warm Analog Tube Drive (`tanh` soft saturation)
                if (driveAmt > 0.01) {
                    val drv = 1.0 + driveAmt * 2.2
                    outL = tanh((outL / 32768.0) * drv) * 30500.0
                    outR = tanh((outR / 32768.0) * drv) * 30500.0
                }

                // 8. Night Mode / Dynamic Normalizer (smoothly balances loud & quiet parts)
                if (doNight) {
                    val peak = maxOf(abs(outL), abs(outR)) / 32768.0
                    compEnv = compEnv * 0.996 + peak * 0.004
                    val targetGain = (0.34 / compEnv.coerceAtLeast(0.08)).coerceIn(0.65, 1.55)
                    outL *= targetGain
                    outR *= targetGain
                }

                // Soft safety limiter to prevent harsh digital clipping
                val limL = if (abs(outL) > 31000.0) tanh(outL / 32768.0) * 32760.0 else outL
                val limR = if (abs(outR) > 31000.0) tanh(outR / 32768.0) * 32760.0 else outR

                output.putShort(limL.toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort())
                output.putShort(limR.toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort())
            }
        } else {
            while (inputBuffer.remaining() >= 2) {
                val s = inputBuffer.short
                val norm = s.toDouble() / 32768.0
                lpLeft += lpAlpha * (norm - lpLeft)
                bassEnergySum += lpLeft * lpLeft
                bassFrames++
                output.putShort(s)
            }
        }

        while (inputBuffer.hasRemaining()) {
            output.put(inputBuffer.get())
        }

        if (bassFrames > 0) {
            val rms = sqrt(bassEnergySum / bassFrames)
            slowBassBaseline = slowBassBaseline * 0.985 + rms * 0.015
            val transient = ((rms - slowBassBaseline) * 18.0).coerceIn(0.0, 1.0)
            val body = ((rms - 0.025).coerceAtLeast(0.0) * 4.5).coerceIn(0.0, 0.55)
            val target = (transient + body).coerceIn(0.0, 1.0)
            smoothPunch = if (target > smoothPunch) {
                smoothPunch * 0.22 + target * 0.78
            } else {
                smoothPunch * 0.78 + target * 0.22
            }
            liveBassPunch.set(abs(smoothPunch).toFloat().coerceIn(0f, 1f))
        }

        output.flip()
    }

    override fun onReset() {
        phaseRad = 0.0
        lpLeft = 0.0
        lpRight = 0.0
        trebLpL = 0.0
        trebLpR = 0.0
        shadowLp = 0.0
        lofiLpL = 0.0
        lofiLpR = 0.0
        compEnv = 0.15
        smoothPunch = 0.0
        itdBuf.fill(0.0)
        revBufL1.fill(0.0)
        revBufR1.fill(0.0)
        revBufL2.fill(0.0)
        revBufR2.fill(0.0)
        liveBassPunch.set(0f)
    }
}

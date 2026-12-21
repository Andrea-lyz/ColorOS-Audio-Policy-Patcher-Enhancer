// Volume compensation for direct output through the speaker, added to libaudiopolicymanagerdefault.so
// (PJZ110 ColorOS 17.0.2.300). common/direct.sh writes the assembled bytes; tools/build_direct.py makes them.
//
// AudioPolicyManager::checkAndSetVolume hands the volume to the output at 0xb553c:
//     fmov s0, s8          <- replaced by: bl direct_volume
//     outputDesc->setVolume(s0 = volume in dB, ...)
// At that point s8 = volume in dB, x21 = output descriptor, x28 = std::set<audio_devices_t>*.
// All three are callee-saved, and nothing else is live in caller-saved registers.
//
// Extra gain: +4 dB up to -23.3 dB (step 74 of 160), falling linearly to 0 at -11 dB (step 120),
// plus the user's offset; the result never exceeds 0 dB. The slope is below 1, so a higher step
// is always louder. Everything but a plain direct output that plays only through the speaker is left alone.

    .equ    PROPERTY_GET_INT32, 0xd60d8     // PLT entry
    .equ    DIRECT_VOLUME, 0xd7380          // free space after .plt, same page

    .text
direct_volume:
    paciasp
    fmov    s0, s8
    ldr     x8, [x21, #0x178]       // audio_output_flags_t &mFlags
    ldr     w8, [x8]
    cmp     w8, #1                  // exactly AUDIO_OUTPUT_FLAG_DIRECT: no offload, VoIP or A/V sync
    b.ne    1f
    ldr     x8, [x28, #0x10]        // one device only
    cmp     x8, #1
    b.ne    1f
    ldr     x8, [x28]
    ldr     w8, [x8, #0x1c]
    cmp     w8, #2                  // AUDIO_DEVICE_OUT_SPEAKER
    b.ne    1f
    ldr     s1, minimum             // step 0 and mute; also leaves on NaN
    fcmp    s8, s1
    b.le    1f

    stp     x29, x30, [sp, #-16]!
    mov     x29, sp
    adr     x0, name
    mov     w1, wzr
    bl      direct_volume + PROPERTY_GET_INT32 - DIRECT_VOLUME
    ldp     x29, x30, [sp], #16
    fmov    s0, s8
    add     w8, w0, #12             // outside -12..12: compensation off
    cmp     w8, #24
    b.hi    1f

    fmov    s1, #-11.0
    fsub    s1, s1, s8
    ldr     s2, slope
    fmul    s1, s1, s2
    movi    d3, #0
    fmaxnm  s1, s1, s3
    fmov    s2, #4.0
    fminnm  s1, s1, s2
    scvtf   s2, w0
    fadd    s1, s1, s2
    fadd    s0, s8, s1
    fminnm  s0, s0, s3
1:  autiasp
    ret

    .balign 4
minimum:    .float  -100.0
slope:      .float  0.3252033           // 4 / 12.3
name:       .asciz  "debug.cme.direct_volume"
    .balign 4

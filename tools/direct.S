// Direct output per app, and its volume on the speaker, added to libaudiopolicymanagerdefault.so
// (PJZ110 ColorOS 17.0.2.300). common/direct.sh writes the assembled bytes; tools/build_direct.py makes them.
//
// Every app can have the property debug.cme.app.<app id> (written by common/apps.sh and the web page):
//     bit 0       give this app direct output: from 88.2 kHz on the speaker, from 44.1 kHz on a USB DAC
//     bit 2       with bit 0: from 44.1 kHz on the speaker too
//     bit 1       bits 8-15 hold its own volume offset + 64, used instead of debug.cme.direct_volume
// Offsets are -12..12 dB; any other value switches the compensation off. Missing means 0.

    .equ    BASE, 0xd7380                   // free space after .plt, same page
    .equ    PROPERTY_GET_INT32, 0xd60d8     // PLT entry
    .equ    CLIENTS, 0xdb200                // zeroed and unused end of the .bss page
    .equ    SLOTS, 8
    .equ    ANY_RATE, CLIENTS + 8 * SLOTS + 4       // 1 while a request below 88.2 kHz is let through
    .equ    IS_ACTIVE, 0xd5d78              // PLT entry: AudioOutputDescriptor::isActive(uint32_t inPastMs)
    .equ    GET_PHONE_STATE, 0x7d2f8        // AudioPolicyManager::getPhoneState()

    .text
code:
    b       direct_volume                   // fixed entry points for the hooks
    b       direct_route
    b       effects_gate
    b       open_gate
    b       takeover

// AudioPolicyManager::getOutputForAttrInt asks for an output at 0x4b048:
//     blr x9               <- replaced by: bl direct_route
//     getOutputForDevices(x0 this, x1 DeviceVector&, w2 session, x3 audio_attributes_t*, x4 audio_config_t*,
//                         x5 audio_output_flags_t*, x6 isSpatialized, x7 mixer attributes, [sp] bool)
// The caller keeps the uid at [sp, #0x5c]. The device is already chosen, so only the speaker and USB are affected.
// For a listed app the request becomes the one a player makes when it asks for direct output itself.
// If no direct output can be opened, ask again with the original flags: exactly the untouched behaviour.
// Below 88.2 kHz the system refuses direct output in two places; see the gates below. A player that asks
// for direct output itself needs no change here but has to pass them too.
direct_route:
    ldr     w10, [x5]
    tst     w10, #~8                        // nothing requested, or deep buffer
    b.eq    1f
    and     w11, w10, #~8
    cmp     w11, #1                         // the player asked for direct output itself
    b.ne    0f
    ldr     w11, [sp, #0x5c]
    mov     x17, x30
    bl      remember
    mov     x30, x17
    ldr     w11, [x4]
    ldr     w12, rate
    cmp     w11, w12
    b.lo    1f
0:  mov     x16, x9
    br      x16

1:  ldr     w11, [x1, #0x38]                // one device only
    cmp     w11, #1
    b.ne    0b
    ldr     x11, [x1, #0x28]
    ldr     w13, [x11, #0x1c]
    cmp     w13, #2                         // AUDIO_DEVICE_OUT_SPEAKER
    mov     w12, #0x4000000                 // AUDIO_DEVICE_OUT_USB_HEADSET
    ccmp    w13, w12, #4, ne
    mov     w12, #0x4000                    // AUDIO_DEVICE_OUT_USB_DEVICE
    ccmp    w13, w12, #4, ne
    b.ne    0b
    ldr     w11, [x3, #4]
    cmp     w11, #1                         // AUDIO_USAGE_MEDIA (or unknown)
    b.hi    0b
    ldp     w11, w12, [x4]
    cmp     w12, #3                         // AUDIO_CHANNEL_OUT_STEREO
    b.ne    0b
    ldr     w12, low_rate
    cmp     w11, w12
    b.lo    0b
    ldrb    w11, [x4, #0xb]                 // linear PCM
    cbnz    w11, 0b

    ldr     w10, [x5]                       // remember changes it
    ldr     w11, [sp, #0x5c]
    ldrb    w12, [sp]
    paciasp
    stp     x29, x30, [sp, #-0x70]!
    mov     x29, sp
    stp     x0, x1, [sp, #0x10]
    stp     x2, x3, [sp, #0x20]
    stp     x4, x5, [sp, #0x30]
    stp     x6, x7, [sp, #0x40]
    stp     x9, x10, [sp, #0x50]
    stp     x11, x12, [sp, #0x60]
    str     w13, [sp, #0x64]
    mov     w0, w11
    bl      app_setting
    tbz     w0, #0, 4f
    ldr     x4, [sp, #0x30]
    ldr     w11, [x4]
    ldr     w12, rate
    cmp     w11, w12
    cset    w12, lo
    bic     w11, w12, w0, lsr #2            // a low rate, but the app is not set to every rate
    ldr     w13, [sp, #0x64]
    cmp     w13, #2                         // which only matters on the speaker
    csel    w11, w11, wzr, eq
    tbnz    w11, #0, 4f
    str     w12, [sp, #0x6c]
    ldr     x0, [sp, #0x10]
    bl      code + GET_PHONE_STATE - BASE   // ringing or in a call: leave everything as it is
    cbnz    w0, 4f
    ldr     w11, [sp, #0x60]
    ldr     w2, [sp, #0x20]
    bl      remember
    ldr     x5, [sp, #0x38]
    ldr     w10, [sp, #0x58]
    tst     w10, #1
    b.ne    3f
    mov     w10, #1                         // AUDIO_OUTPUT_FLAG_DIRECT
    str     w10, [x5]
3:  ldr     w12, [sp, #0x6c]
    adr     x11, code + ANY_RATE - BASE
    str     w12, [x11]
    bl      5f
    adr     x11, code + ANY_RATE - BASE
    str     wzr, [x11]
    ldr     w10, [sp, #0x58]
    tbnz    w10, #0, 6f                     // its own request: the system has already fallen back
    ldr     x5, [sp, #0x38]
    ldr     w11, [x5]
    tbnz    w11, #0, 6f                     // got it
    str     w10, [x5]
4:  bl      5f
6:  ldp     x29, x30, [sp], #0x70
    autiasp
    ret

5:  paciasp                                 // the original call, with its stack argument
    stp     x29, x30, [sp, #-0x20]!
    ldp     x0, x1, [x29, #0x10]
    ldp     x2, x3, [x29, #0x20]
    ldp     x4, x5, [x29, #0x30]
    ldp     x6, x7, [x29, #0x40]
    ldp     x9, x10, [x29, #0x50]
    ldr     w12, [x29, #0x68]
    sub     sp, sp, #0x10
    strb    w12, [sp]
    blr     x9
    add     sp, sp, #0x10
    ldp     x29, x30, [sp], #0x20
    autiasp
    ret

// getOutputForDevices lets the effects code of the system extension look at the request at 0x815c4:
//     blr x8               <- replaced by: bl effects_gate
//     forceOutputForMusicEffects(x0 this, x1 bool&, x2 flags*, x3 devices, w4 session, w5 stream, x6 audio_config_t*)
// It removes the direct flag below 88.2 kHz. A marked request is shown to it as 88.2 kHz.
effects_gate:
    adr     x16, code + ANY_RATE - BASE
    ldr     w16, [x16]
    cbnz    w16, 1f
    mov     x16, x8
    br      x16
1:  paciasp
    stp     x29, x30, [sp, #-0x70]!
    mov     x29, sp
    ldp     q0, q1, [x6]                    // audio_config_t, 0x58 bytes
    ldp     q2, q3, [x6, #0x20]
    ldr     q4, [x6, #0x40]
    ldr     x9, [x6, #0x50]
    stp     q0, q1, [sp, #0x10]
    stp     q2, q3, [sp, #0x30]
    str     q4, [sp, #0x50]
    str     x9, [sp, #0x60]
    add     x6, sp, #0x10
    ldr     w9, rate
    str     w9, [x6]
    blr     x8
    ldp     x29, x30, [sp], #0x70
    autiasp
    ret

// openDirectOutput looks at the rate at 0x4f308 while an effect is on that cannot be offloaded:
//     ldr w8, [x22]        <- replaced by: bl open_gate
// Below 88.2 kHz it refuses. Only w8, x16 and x17 change.
open_gate:
    ldr     w8, [x22]
    adr     x16, code + ANY_RATE - BASE
    ldr     w16, [x16]
    cbz     w16, 1f
    ldr     w8, rate
1:  ret

// There is only one direct output. openDirectOutput has found it open at 0x4f538 (x23 = its descriptor):
//     ldr w0, [sp, #0x44]; bl takeover; tbz w0, #0, <keep it>; b <close it>
// It may be closed if it holds the player's previous song: the same session w0, or an older one of the same app,
// for players that take a new session for every song. The new song often asks while the old one is still stopping.
// Sessions only count up. A song that lost the output asks again with its old session at once, often before the new
// song has started: it must not take the output back, silent or not, or creating the new song's track fails.
// For other apps it may be closed if nothing plays through it: a paused player would otherwise block all others.
takeover:
    ldr     w8, [x23, #0x1ec]
    cmp     w8, w0
    b.eq    4f
    adr     x9, code + CLIENTS - BASE
    mov     w10, #SLOTS
    mov     w11, #-1                        // uid of the old session, not known yet
    mov     w12, #-2                        // uid of the new session, not known yet
2:  ldp     w13, w14, [x9], #8
    cmp     w13, w8
    csel    w11, w14, w11, eq
    cmp     w13, w0
    csel    w12, w14, w12, eq
    subs    w10, w10, #1
    b.ne    2b
    cmp     w11, w12
    b.ne    3f
    cmp     w8, w0                          // the same app
    cset    w0, lt
    ret
3:  paciasp
    stp     x29, x30, [sp, #-16]!
    mov     x29, sp
    mov     x0, x23
    mov     w1, wzr
    bl      code + IS_ACTIVE - BASE
    ldp     x29, x30, [sp], #16
    autiasp
    and     w0, w0, #1
    eor     w0, w0, #1
    ret
4:  mov     w0, #1
    ret

// Note that session w2 belongs to uid w11. Only x10 and x12-x15 change.
// The policy manager holds its lock here and in checkAndSetVolume.
remember:
    adr     x10, code + CLIENTS - BASE      // { int session; uint32_t uid; } [SLOTS]; int next;
    mov     x12, x10
    mov     w13, #SLOTS
1:  ldr     w14, [x12]
    cmp     w14, w2
    b.eq    2f
    add     x12, x12, #8
    subs    w13, w13, #1
    b.ne    1b
    ldr     w13, [x10, #8 * SLOTS]
    add     x12, x10, w13, uxtw #3
    add     w13, w13, #1
    and     w13, w13, #SLOTS - 1
    str     w13, [x10, #8 * SLOTS]
2:  stp     w2, w11, [x12]
    ret

// w0 = property debug.cme.app.<app id of uid w0>; a clone of the app for another user has the same app id
app_setting:
    paciasp
    stp     x29, x30, [sp, #-0x30]!
    mov     x29, sp
    ldr     w10, users
    udiv    w11, w0, w10
    msub    w0, w11, w10, w0
    add     x9, sp, #0x2f
    strb    wzr, [x9]
    mov     w10, #10
1:  udiv    w11, w0, w10
    msub    w12, w11, w10, w0
    add     w12, w12, #'0'
    strb    w12, [x9, #-1]!
    mov     w0, w11
    cbnz    w0, 1b
    adr     x12, app_name
    ldr     x10, [x12]
    ldur    x11, [x12, #6]
    sub     x0, x9, #14
    str     x10, [x0]
    stur    x11, [x0, #6]
    mov     w1, wzr
    bl      code + PROPERTY_GET_INT32 - BASE
    ldp     x29, x30, [sp], #0x30
    autiasp
    ret

// AudioPolicyManager::checkAndSetVolume hands the volume to the output at 0xb553c:
//     fmov s0, s8          <- replaced by: bl direct_volume
//     outputDesc->setVolume(s0 = volume in dB, ...)
// At that point s8 = volume in dB, x21 = output descriptor, x28 = std::set<audio_devices_t>*.
// All three are callee-saved, and nothing else is live in caller-saved registers.
//
// Extra gain: +4 dB up to -23.3 dB (step 74 of 160), falling linearly to 0 at -11 dB (step 120),
// plus the user's offset; the result never exceeds 0 dB. The slope is below 1, so a higher step
// is always louder. Everything but a plain direct output that plays only through the speaker is left alone.
direct_volume:
    paciasp
    fmov    s0, s8
    ldr     x8, [x21, #0x178]               // audio_output_flags_t &mFlags
    ldr     w8, [x8]
    cmp     w8, #1                          // exactly AUDIO_OUTPUT_FLAG_DIRECT: no offload, VoIP or A/V sync
    b.ne    1f
    ldr     x8, [x28, #0x10]                // one device only
    cmp     x8, #1
    b.ne    1f
    ldr     x8, [x28]
    ldr     w8, [x8, #0x1c]
    cmp     w8, #2                          // AUDIO_DEVICE_OUT_SPEAKER
    b.ne    1f
    ldr     s1, minimum                     // step 0 and mute; also leaves on NaN
    fcmp    s8, s1
    b.le    1f

    stp     x29, x30, [sp, #-16]!
    mov     x29, sp
    ldr     w9, [x21, #0x1ec]               // session the direct output was opened for
    adr     x10, code + CLIENTS - BASE
    mov     w11, #SLOTS
2:  ldp     w12, w0, [x10], #8
    cmp     w12, w9
    b.eq    3f
    subs    w11, w11, #1
    b.ne    2b
    b       4f
3:  bl      app_setting
    tbz     w0, #1, 4f
    ubfx    w0, w0, #8, #8
    sub     w0, w0, #64
    b       5f
4:  adr     x0, name
    mov     w1, wzr
    bl      code + PROPERTY_GET_INT32 - BASE
5:  ldp     x29, x30, [sp], #16
    fmov    s0, s8
    add     w8, w0, #12                     // outside -12..12: compensation off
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
rate:       .word   88200
low_rate:   .word   44100
users:      .word   100000                      // uids per user
minimum:    .float  -100.0
slope:      .float  0.3252033                   // 4 / 12.3
name:       .asciz  "debug.cme.direct_volume"
app_name:   .ascii  "debug.cme.app."
    .balign 4

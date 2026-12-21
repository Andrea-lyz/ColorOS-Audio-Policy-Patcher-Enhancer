// Direct output per app, and its volume on the speaker, added to libaudiopolicymanagerdefault.so
// (PJZ110 ColorOS 17.0.2.300). common/direct.sh writes the assembled bytes; tools/build_direct.py makes them.
//
// Every app can have the property debug.cme.app.<app id> (written by common/apps.sh and the web page):
//     bit 0       give this app direct output
//     bit 1       bits 8-15 hold its own volume offset + 64, used instead of debug.cme.direct_volume
// Offsets are -12..12 dB; any other value switches the compensation off. Missing means 0.

    .equ    BASE, 0xd7380                   // free space after .plt, same page
    .equ    PROPERTY_GET_INT32, 0xd60d8     // PLT entry
    .equ    CLIENTS, 0xdb200                // zeroed and unused end of the .bss page
    .equ    SLOTS, 8

    .text
code:
    b       direct_volume                   // fixed entry points for the two hooks
    b       direct_route

// AudioPolicyManager::getOutputForAttrInt asks for an output at 0x4b048:
//     blr x9               <- replaced by: bl direct_route
//     getOutputForDevices(x0 this, x1 DeviceVector&, w2 session, x3 audio_attributes_t*, x4 audio_config_t*,
//                         x5 audio_output_flags_t*, x6 isSpatialized, x7 mixer attributes, [sp] bool)
// The caller keeps the uid at [sp, #0x5c]. The device is already chosen, so only the speaker is affected.
// For a listed app the request becomes the one a player makes when it asks for direct output itself.
// If no direct output can be opened, ask again with the original flags: exactly the untouched behaviour.
direct_route:
    ldr     w10, [x5]
    tst     w10, #~8                        // nothing requested, or deep buffer
    b.eq    1f
    and     w11, w10, #~8
    cmp     w11, #1                         // the player asked for direct output itself
    b.eq    2f
0:  mov     x16, x9
    br      x16

1:  ldr     w11, [x1, #0x38]                // one device only
    cmp     w11, #1
    b.ne    0b
    ldr     x11, [x1, #0x28]
    ldr     w11, [x11, #0x1c]
    cmp     w11, #2                         // AUDIO_DEVICE_OUT_SPEAKER
    b.ne    0b
    ldr     w11, [x3, #4]
    cmp     w11, #1                         // AUDIO_USAGE_MEDIA (or unknown)
    b.hi    0b
    ldp     w11, w12, [x4]
    cmp     w12, #3                         // AUDIO_CHANNEL_OUT_STEREO
    b.ne    0b
    ldr     w12, rate
    cmp     w11, w12
    b.lo    0b
    ldrb    w11, [x4, #0xb]                 // linear PCM
    cbnz    w11, 0b
    b       3f
2:  ldr     w11, [sp, #0x5c]                // only remember who it is
    mov     x17, x30
    bl      remember
    mov     x30, x17
    b       0b

3:  ldr     w11, [sp, #0x5c]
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
    mov     w0, w11
    bl      app_setting
    tbz     w0, #0, 4f
    ldr     w11, [sp, #0x60]
    ldr     w2, [sp, #0x20]
    bl      remember
    ldr     x5, [sp, #0x38]
    mov     w10, #1                         // AUDIO_OUTPUT_FLAG_DIRECT
    str     w10, [x5]
    bl      5f
    ldr     x5, [sp, #0x38]
    ldr     w10, [x5]
    tbnz    w10, #0, 6f                     // got it
    ldr     w10, [sp, #0x58]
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
users:      .word   100000                      // uids per user
minimum:    .float  -100.0
slope:      .float  0.3252033                   // 4 / 12.3
name:       .asciz  "debug.cme.direct_volume"
app_name:   .ascii  "debug.cme.app."
    .balign 4

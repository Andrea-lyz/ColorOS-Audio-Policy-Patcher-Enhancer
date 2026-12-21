#!/system/bin/sh
# shellcheck shell=sh
# Filter of the system mixer when it converts the sample rate of a song (libaudioprocessing,
# AudioResamplerDyn). It reads both properties whenever it starts a new conversion, for outputs from
# 48 kHz up; unset means 32 and 90. Songs with direct output do not pass through it.
# Needs direct_resetprop from direct.sh.
RESAMPLER_LENGTH=ro.audio.resampler.psd.halflength
RESAMPLER_STOPBAND=ro.audio.resampler.psd.stopband

resampler_setting() {
    resampler_value=$(sed -n 's/^RESAMPLER_HQ=\([01]\).*/\1/p' "$MODDIR/config.conf" 2>/dev/null | tail -n 1)
    printf '%s\n' "${resampler_value:-1}"
}

resampler_apply() (
    length=$(getprop "$RESAMPLER_LENGTH")
    stopband=$(getprop "$RESAMPLER_STOPBAND")
    # Anything but the built-in values and ours was chosen by the system or another module.
    case "$length/$stopband" in
        /|/90|/120|32/|32/90|32/120|96/|96/90|96/120) ;;
        *) policy_log "Resampler: already set to $length/$stopband by something else, left alone"; exit 0 ;;
    esac
    if [ "$(resampler_setting)" = 1 ]; then new=96/120
    elif [ "$length/$stopband" = / ]; then exit 0
    else new=32/90
    fi
    [ "$length/$stopband" != "$new" ] || exit 0
    if direct_resetprop "$RESAMPLER_LENGTH" "${new%/*}" && direct_resetprop "$RESAMPLER_STOPBAND" "${new#*/}"; then
        policy_log "Resampler: half length ${new%/*}, stop band ${new#*/} dB"
    else
        policy_log 'WARNING: could not set the resampler properties'
        exit 1
    fi
)

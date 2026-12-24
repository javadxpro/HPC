#!/system/bin/sh
# HPC-PLUGIN: name=adapter_xiaomi_vayu version=2 min_core=1.10 perms=env,cpu,gpu
#
# Device adapter: Xiaomi POCO X3 Pro (codename vayu, India: bhima)
# SoC: Snapdragon 860 (SM8150-AC, Kryo 485: 1x2.96 + 3x2.42 + 4x1.78 GHz)
# GPU: Adreno 640 (kgsl)
#
# This plugin is a reference implementation of the device-adapter
# pattern. It only acts when the codename matches, registers
# device-specific knowledge, and exposes vendor controls that the
# generic discovery does not name. Everything it exposes still passes
# the core validation/protection/change-log pipeline.
#
# ROM note (v1.12.3): on the stock MIUI 14 rom the thermal/perf stack
# belongs to MIUI (vendor thermal-engine + PowerKeeper/game tuner),
# which throttles on skin temperature and rewrites CPU/GPU freq
# windows itself. HPC's core handles that generically - auto renderer
# never forces skiavk on MIUI and the thermal ladder is capped (see
# detector.sh detect_miui, graphics_manager.sh, thermal_manager.sh);
# this adapter only surfaces the fact in the capability registry/UI
# so "why is auto-Vulkan off?" is answerable on-device.

_adapter_vayu_ok() {
    if command -v device_is_vayu >/dev/null 2>&1; then
        device_is_vayu && return 0
        return 1
    fi
    case "$(getprop ro.product.device 2>/dev/null)" in
        vayu|bhima) return 0 ;;
    esac
    return 1
}

adapter_xiaomi_vayu_init() {
    _adapter_vayu_ok || return 0
    km_plugin_register env.soc "SoC (adapter: vayu)" "-" "info" "str" \
        "Qualcomm SM8150-AC (Snapdragon 860), 1x2.96+3x2.42+4x1.78 GHz Kryo 485 - adapter-provided metadata" 2>/dev/null
    # kgsl on SD860: the GPU busy counter and clock are the reliable
    # knobs; devfreq governor support is kernel-build dependent, so
    # only register the clock control when the node actually exists.
    if [ -f /sys/class/kgsl/kgsl-3d0/gpuclk ]; then
        km_plugin_register plugin.vayu_gpu_clock "Adreno 640 GPU clock" "/sys/class/kgsl/kgsl-3d0/gpuclk" "info" "int" \
            "kHz; 0 = clocked down to sleep (normal when idle)" 2>/dev/null
    fi
    if command -v detect_miui >/dev/null 2>&1 && detect_miui; then
        HPC_VAYU_MIUI=1
        km_plugin_register env.rom "ROM (adapter: vayu)" "-" "info" "str" \
            "MIUI $(detect_miui_version 2>/dev/null) - thermal/perf owned by MIUI (thermal-engine/PowerKeeper); HPC auto-Vulkan off, thermal caps on" 2>/dev/null
        log_info "adapter active: xiaomi_vayu (SM8150-AC/Adreno 640) on MIUI - HPC defers to MIUI thermal/graphics tuning"
    else
        log_info "adapter active: xiaomi_vayu (SM8150-AC/Adreno 640)"
    fi
    return 0
}

# monitor extra: expose adapter info in the JSON the UI can render
km_mon_adapter_xiaomi_vayu_extra() {
    _adapter_vayu_ok || return 0
    printf '{"adapter":"xiaomi_vayu","soc":"SM8150-AC (SD860)","gpu":"Adreno 640"}'
}

adapter_xiaomi_vayu_init
return 0

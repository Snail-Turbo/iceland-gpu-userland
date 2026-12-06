#!/usr/bin/env bash
# Host tests of the A8XX (gen8, Adreno 840) PM4 path on the runner, with the SDK's clang (-Werror, ASan / UBSan):
#   a8xx_desc_route_test  gen8 bindless descriptors and their per-chip routing (A7XX packers unchanged)
#   a8xx_live_route_test  the live emit call the FFI makes on macOS (borrowed in-process emit, live config) over
#                         metal-plan's example batches planned for the A840 and for the A740
#   a8xx_pipe_limits_test render-pipeline register limits on both instances (patch 0019: ir3 branchstack 64 binds,
#                         66 is refused and the refusal names its check)
#   a8xx_perf_rules_test  the Adreno 840 pass-mode rules (small passes, patch 0024; UBWC colour passes, patch 0027),
#                         FastSync barriers (patch 0025), LRZ in sysmem depth passes (patch 0028) and the extent
#                         of sysmem clears (patch 0030: the render area, nm-gpubench pass_fusion_matrix modelled),
#                         with the built-in defaults, with the five off switches set, with only the UBWC-pass
#                         rule off, with only LRZ off and with only the clear extent off; the A830 and the A740
#                         are unchanged
# Nothing runs on a GPU. Inputs: ./nm (NativeMetal with the patch series), $RUST, $SDK_PATH. Logs: artifacts/nm.
set -euo pipefail

N="$PWD/nm"
W="$RUNNER_TEMP/a8xx-host"
logs="$PWD/artifacts/nm"
mkdir -p "$W" "$logs"
log="$logs/a8xx-host-tests.txt"
: > "$log"

pm4="$N/cpp/pm4-a740"
# shellcheck disable=SC2054  # the comma belongs to -fsanitize=address,undefined
cxx=(xcrun clang++ -std=c++20 -isysroot "$SDK_PATH" -O1 -Wall -Wextra -Wno-missing-field-initializers -Werror
     -fsanitize=address,undefined -fno-omit-frame-pointer -fno-sanitize-recover=undefined
     -I"$N/schema/include" -I"$pm4/include" -I"$pm4/third_party/mesa-registers/generated"
     -I"$N/cpp/pm4-a8xx/include" -I"$N/cpp/pm4-a830/include")
src=("$pm4/src/ib_writer.cpp" "$pm4/src/emitter.cpp" "$pm4/src/sysmem_3d.cpp" "$pm4/src/gmem_a740.cpp"
     "$pm4/src/ubwc_a740.cpp" "$pm4/src/descriptors_a740.cpp" "$N"/cpp/pm4-a8xx/src/*.cpp
     "$N/cpp/pm4-a830/src/descriptors_a830.cpp")

"${cxx[@]}" "${src[@]}" "$N/cpp/pm4-a8xx/tests/a8xx_desc_route_test.cpp" -o "$W/a8xx_desc_route_test" 2>&1 | tee -a "$log"
"${cxx[@]}" "${src[@]}" "$N/cpp/pm4-a8xx/tests/a8xx_live_route_test.cpp" -o "$W/a8xx_live_route_test" 2>&1 | tee -a "$log"

"${cxx[@]}" "${src[@]}" "$N/cpp/pm4-a8xx/tests/a8xx_pipe_limits_test.cpp" -o "$W/a8xx_pipe_limits_test" 2>&1 | tee -a "$log"
"${cxx[@]}" "${src[@]}" "$N/cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp" -o "$W/a8xx_perf_rules_test" 2>&1 | tee -a "$log"

"$W/a8xx_desc_route_test" "$W/desc.rd" 2>&1 | tee -a "$log"
"$W/a8xx_pipe_limits_test" 2>&1 | tee -a "$log"
"$W/a8xx_perf_rules_test" on 2>&1 | tee -a "$log"
NATIVE_METAL_A840_SMALL_PASS_PIXELS=0 NATIVE_METAL_DISABLE_FAST_SYNC=1 NATIVE_METAL_DISABLE_A840_COMPOSITOR_SYSMEM=1 \
    NATIVE_METAL_DISABLE_LRZ=1 NATIVE_METAL_DISABLE_A840_SYSMEM_CLEAR_AREA=1 \
    "$W/a8xx_perf_rules_test" off 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_A840_COMPOSITOR_SYSMEM=1 "$W/a8xx_perf_rules_test" comp-off 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_LRZ=1 "$W/a8xx_perf_rules_test" lrz-off 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_A840_SYSMEM_CLEAR_AREA=1 "$W/a8xx_perf_rules_test" clear-off 2>&1 | tee -a "$log"

# metal-plan's example batches (the same examples the host chain uses), planned for each chip.
export CARGO_TARGET_DIR="$RUNNER_TEMP/cargo-host"
exs=(emit_sample_batch emit_sysmem_3d_batch emit_gmem_3d_batch emit_ubwc4_batch emit_msaa4x_vp16_batch
     emit_layer6_7_batch emit_layer8a_batch emit_cp_packets_batch)
for chip in 0x43050a01 0x44050a31; do
    mkdir -p "$W/$chip"
    for ex in "${exs[@]}"; do
        if [ "$chip" = 0x44050a31 ]; then
            NM_PLAN_CHIP_ID=$chip cargo "+$RUST" run -q --manifest-path "$N/Cargo.toml" -p metal-plan --example "$ex" \
                -- "$W/$chip/$ex.batch" >> "$log" 2>&1
        else
            cargo "+$RUST" run -q --manifest-path "$N/Cargo.toml" -p metal-plan --example "$ex" \
                -- "$W/$chip/$ex.batch" >> "$log" 2>&1
        fi
    done
    mkdir -p "$W/out-$chip"
    "$W/a8xx_live_route_test" "$W/out-$chip" "$chip" "$W/$chip"/*.batch 2>&1 | tee -a "$log"
done
grep -c '^PASS' "$log" | sed 's/^/PASS lines: /' | tee -a "$log"

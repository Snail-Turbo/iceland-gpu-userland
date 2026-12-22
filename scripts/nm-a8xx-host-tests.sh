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
#                         with the built-in defaults, with the six off switches set, with only the UBWC-pass
#                         rule off, with only LRZ off and with only the clear extent off; the A830 and the A740
#                         are unchanged. Patch 0033: scissored passes keep GMEM in every mode; patch 0034: the
#                         GMEM scissor clip, and with NATIVE_METAL_DISABLE_GMEM_SCISSOR_CLIP=1 (clip-off) none;
#                         patch 0046: FastSync built in (every mode; fsync-on sets 0035's no longer read opt-in),
#                         off with NATIVE_METAL_DISABLE_FAST_SYNC=1 (fsync-off, fsync-refused, off); patch 0045: scissored
#                         UBWC passes asked in sysmem clear their render area; patch 0038: the framebuffer-fetch
#                         drain before the reading draws of an A840 sysmem pass (every mode), before every draw of
#                         it with NATIVE_METAL_FB_FETCH_DRAIN=2 (fbd-all), FLUSH_PER_OVERLAP with
#                         NATIVE_METAL_FB_FETCH_SPM=1 (fbd-spm); =0 (fbd-off) is the next step of nm.yml;
#                         patch 0041: the A840 sysmem-first rule (unclipped passes no other rule takes go to
#                         sysmem; scissored ones too with NATIVE_METAL_A840_SYSMEM_FIRST=2, first-2; =0, first-off,
#                         is a step of nm.yml; the "off" run sets it to 0 with the other off switches);
#                         patch 0186: passes into a level of a depth/stencil texture (dsmips), two rule settings
#   nm_ws_capture_skip_test  patch 0178: the WindowServer capture-wait skip rule (nm-capskip), the reason of each
#                         kept wait, the -commit rules (a skipped write still waits for its submission, no offload)
#                         and the 10 s cadence of its nmv2-wscap counter line
#   nm_surface_use_count_test  patches 0179, 0183, 0185: the WindowServer IOSurface use count (nm-usecount): seeded
#                         random collect / commit / submit / complete / fail / device lost / drop / dealloc rounds
#                         on a clock with the 40 ms hold limit; every count back at 0, never below 0, never
#                         lowered twice, no hold past 40 ms; sole_holder; prohibited surfaces never touched;
#                         CAMetalLayer drawables never collected
#   scanout_verdict_test  patches 0184, 0185: the nm-gpubench scanoutubwc verdict (yes / no / not measured), the same
#                         rule for a single run and for --scanout-compare
#   nm_xr10_test          patch 0189: wide colour (nm-xr10-apps): every 10-bit code and every half-float number through
#                         the conversion, what a view may be, regions with gaps between rows and images
#   air_tag_a / _b        patch 0032: the build tag in the AIR disk cache's key and file header (two tags, real
#                         air_cache.cpp: different keys, MISMATCH across tags, HIT within one; no tag = no compile)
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
    NATIVE_METAL_DISABLE_LRZ=1 NATIVE_METAL_DISABLE_A840_SYSMEM_CLEAR_AREA=1 NATIVE_METAL_DISABLE_GMEM_SCISSOR_CLIP=1 \
    NATIVE_METAL_A840_SYSMEM_FIRST=0 "$W/a8xx_perf_rules_test" off 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_A840_COMPOSITOR_SYSMEM=1 "$W/a8xx_perf_rules_test" comp-off 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_LRZ=1 "$W/a8xx_perf_rules_test" lrz-off 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_A840_SYSMEM_CLEAR_AREA=1 "$W/a8xx_perf_rules_test" clear-off 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_GMEM_SCISSOR_CLIP=1 "$W/a8xx_perf_rules_test" clip-off 2>&1 | tee -a "$log"
NATIVE_METAL_ENABLE_FAST_SYNC=1 "$W/a8xx_perf_rules_test" fsync-on 2>&1 | tee -a "$log"
NATIVE_METAL_ENABLE_FAST_SYNC=1 NATIVE_METAL_DISABLE_FAST_SYNC=1 "$W/a8xx_perf_rules_test" fsync-refused 2>&1 \
    | tee -a "$log"
NATIVE_METAL_DISABLE_FAST_SYNC=1 "$W/a8xx_perf_rules_test" fsync-off 2>&1 | tee -a "$log"
NATIVE_METAL_FB_FETCH_DRAIN=2 "$W/a8xx_perf_rules_test" fbd-all 2>&1 | tee -a "$log"
NATIVE_METAL_FB_FETCH_SPM=1 "$W/a8xx_perf_rules_test" fbd-spm 2>&1 | tee -a "$log"
NATIVE_METAL_A840_SYSMEM_FIRST=2 "$W/a8xx_perf_rules_test" first-2 2>&1 | tee -a "$log"
# Patch 0151: the short present-only IB1 on the A840, and its off switch.
"$W/a8xx_perf_rules_test" present-on 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_PRESENT_SHORT=1 "$W/a8xx_perf_rules_test" present-off 2>&1 | tee -a "$log"
# Patch 0152: pass-profiler entries for blits and indirect dispatches (default off), and the pass profiler with it on.
NATIVE_METAL_PROFILE_PASSES_EXT=1 "$W/a8xx_perf_rules_test" profext-on 2>&1 | tee -a "$log"
"$W/a8xx_perf_rules_test" profext-off 2>&1 | tee -a "$log"
NATIVE_METAL_PROFILE_PASSES_EXT=1 "$W/a8xx_perf_rules_test" prof-on 2>&1 | tee -a "$log"
# Patch 0156: CCU clean before every CCU invalidate on the A840 barrier path, and its off switch.
"$W/a8xx_perf_rules_test" ccuguard-on 2>&1 | tee -a "$log"
NATIVE_METAL_DISABLE_CCU_GUARD=1 "$W/a8xx_perf_rules_test" ccuguard-off 2>&1 | tee -a "$log"
# Patch 0161: the A840 sysmem hardware generic clear (default off), and with NATIVE_METAL_GENERIC_CLEAR=1.
"$W/a8xx_perf_rules_test" genclear-off 2>&1 | tee -a "$log"
NATIVE_METAL_GENERIC_CLEAR=1 "$W/a8xx_perf_rules_test" genclear-on 2>&1 | tee -a "$log"
# Patch 0172 (T1 R1): pipeline colour outputs the render pass leaves nil, word off and on.
"$W/a8xx_perf_rules_test" unmrt-off 2>&1 | tee -a "$log"
NATIVE_METAL_UNBOUND_MRT=1 "$W/a8xx_perf_rules_test" unmrt-on 2>&1 | tee -a "$log"
# Patch 0175 (T1 R2): the legal empty texture packers, the stats word, a pass without an IB1 split unchanged.
"$W/a8xx_perf_rules_test" bsafe-off 2>&1 | tee -a "$log"
NATIVE_METAL_BINDLESS_SAFE=1 "$W/a8xx_perf_rules_test" bsafe-on 2>&1 | tee -a "$log"
# Patch 0176: mipmapped colour textures take the linear chain unless NM_A840_UBWC_MIP=1 (or nm-ubwc-mip=1); the level-0
# upload of 77 sizes and formats lands where the A840 sampler reads, with no value and with =0. (With =1 70 of 77
# differ; that run is a demonstration and fails by design, so it is not a step here.)
"$W/a8xx_perf_rules_test" b2t 2>&1 | tee -a "$log"
NM_A840_UBWC_MIP=0 "$W/a8xx_perf_rules_test" b2t 2>&1 | tee -a "$log"
# Patch 0186: depth/stencil textures with mip levels: in 48 passes into a level every depth, stencil, clear and tile
# address belongs to that level, and places that do not hold the plane are refused; also with the pass-mode rules off.
"$W/a8xx_perf_rules_test" dsmips 2>&1 | tee -a "$log"
NATIVE_METAL_A840_SMALL_PASS_PIXELS=0 NATIVE_METAL_A840_SYSMEM_FIRST=0 "$W/a8xx_perf_rules_test" dsmips 2>&1 \
    | tee -a "$log"
# Patch 0178: a WindowServer capture-shaped write skips the GPU wait only on the main thread inside a frame update younger
# than 150 ms, with nm-capskip on and the begin / finish hook installed; every other write keeps it with its reason; a
# skipped buffer still waits for its submission in -commit; the counter line comes every 10 s.
"${cxx[@]}" "$N/objc/NativeAdrenoMetalV2/tests/nm_ws_capture_skip_test.cpp" -o "$W/nm_ws_capture_skip_test" 2>&1 \
    | tee -a "$log"
"$W/nm_ws_capture_skip_test" 2>&1 | tee -a "$log"
# Patch 0179: in WindowServer an IOSurface a command buffer reads holds one use count from -commit until the buffer has
# finished, failed or gone away; exactly one lower for every raise on every way out (seeded random rounds). Patch 0183:
# never longer than 40 ms (completions before, at and after the limit; lowered_late only when the limit won),
# sole_holder, and surfaces made with kIOSurfaceProhibitUseCount skipped and never touched. Patch 0185: a texture of a
# CAMetalLayer drawable (by its surface name) is never collected, retained, asked or counted (metal_skipped).
"${cxx[@]}" "$N/objc/NativeAdrenoMetalV2/tests/nm_surface_use_count_test.cpp" -o "$W/nm_surface_use_count_test" 2>&1 \
    | tee -a "$log"
"$W/nm_surface_use_count_test" 2>&1 | tee -a "$log"
# Patch 0184: the nm-gpubench scanoutubwc verdict: yes only with both desktop ratios (fixed-function and framebuffer
# fetch) <= 0.5 in system memory, pass counter 1 / 0, same pictures and stable blocks; every other case not measured.
# Patch 0185: also not measured when a desktop content block spreads (p75 - p25) more than 10 % of its median.
"${cxx[@]}" "$N/tools/nm-gpubench/tests/scanout_verdict_test.cpp" -o "$W/scanout_verdict_test" 2>&1 | tee -a "$log"
"$W/scanout_verdict_test" 2>&1 | tee -a "$log"
# Patch 0189: wide colour (BGR10_XR, BGRA10_XR) in programs: the conversion between the 10-bit codes and half-float.
"${cxx[@]}" "$N/objc/NativeAdrenoMetalV2/tests/nm_xr10_test.cpp" -o "$W/nm_xr10_test" 2>&1 | tee -a "$log"
"$W/nm_xr10_test" 2>&1 | tee -a "$log"

# Patch 0032: the build tag in the AIR compiler revision (the disk shader cache's key and file header). air-to-nir's
# real air_cache.cpp, built twice with two tags: the keys differ, a file written under tag A is refused (MISMATCH)
# under tag B, tag A reads its own file back; without a tag (or with a malformed one) the revision header does not compile.
air=(xcrun clang++ -std=c++20 -isysroot "$SDK_PATH" -O1 -Wall -Wextra -Wno-missing-field-initializers -Werror
     -fsanitize=address,undefined -fno-omit-frame-pointer -fno-sanitize-recover=undefined
     -I"$N/cpp/air-to-nir/include" -I"$N/cpp/air-to-nir/src")
airsrc=("$N/cpp/air-to-nir/src/air_cache.cpp" "$N/cpp/air-to-nir/src/mtlb_parser.cpp" "$N/cpp/air-to-nir/tests/test_air_cache_tag.cpp")
"${air[@]}" -DNM_ICELAND_BUILD_TAG='"aaaaaaaaaaaa"' "${airsrc[@]}" -o "$W/air_tag_a" 2>&1 | tee -a "$log"
"${air[@]}" -DNM_ICELAND_BUILD_TAG='"bbbbbbbbbbbb"' "${airsrc[@]}" -o "$W/air_tag_b" 2>&1 | tee -a "$log"
if "${air[@]}" -c "$N/cpp/air-to-nir/tests/test_air_cache_tag.cpp" -o "$W/air_tag_none.o" > "$W/air_tag_none.log" 2>&1; then
    echo "FAIL: air-to-nir compiled without NM_ICELAND_BUILD_TAG" | tee -a "$log"; exit 1
fi
grep -q 'NM_ICELAND_BUILD_TAG is not defined' "$W/air_tag_none.log"
if "${air[@]}" -DNM_ICELAND_BUILD_TAG='"ABC"' -c "$N/cpp/air-to-nir/tests/test_air_cache_tag.cpp" -o "$W/air_tag_bad.o" > "$W/air_tag_bad.log" 2>&1; then
    echo "FAIL: air-to-nir compiled with a malformed NM_ICELAND_BUILD_TAG" | tee -a "$log"; exit 1
fi
echo "PASS: air-to-nir refuses to compile without a 12-hex build tag" | tee -a "$log"
mkdir -p "$W/air-tag-cache"
key=$("$W/air_tag_a" write "$W/air-tag-cache" | tee -a "$log" | sed -n 's/^KEY //p')
[ -n "$key" ]
"$W/air_tag_b" check "$W/air-tag-cache" "$key" 2>&1 | tee -a "$log"
"$W/air_tag_a" same "$W/air-tag-cache" "$key" 2>&1 | tee -a "$log"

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

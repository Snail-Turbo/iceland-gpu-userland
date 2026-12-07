#!/usr/bin/env bash
# NativeAdrenoMetalV2's ObjC++ host runtime test (objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm) on the runner,
# built the way NativeMetal documents it: the FFI with --features host-mock (Rust MockXnuTransport, NOP-IB submits),
# the pm4-a740 sources and NativeAdrenoMetalV2.mm with -DNM_V2_HOST_TEST=1 -DNM_V2_NO_AIR_COMPILER=1, against the
# SDK's Metal.framework. No Adreno hardware or kernel extension is involved.
#
#   nm-objc-tests.sh build        compile and link into $RUNNER_TEMP/objc-test
#   nm-objc-tests.sh run <label>  run it; NM_V2_MOCK_DEVICE (if set) selects the mock's device answers,
#                                 NMV2_OBJC_TEST_FILTER (if set) the tests whose name contains it, and
#                                 NATIVE_METAL_DISABLE_BO_TRIM=1 the off side of the memory-pressure test (patch 0029),
#                                 NATIVE_METAL_DISABLE_POOL_REINIT=1 the off side of the pool re-init test (patch 0037),
#                                 NATIVE_METAL_DISABLE_RB_DRAIN=1 the off side of the A840 barrier drain test (0039),
#                                 NATIVE_METAL_DISABLE_SEAL_WRITES=1 the off side of the buffer-write seal test (0040);
#                                 0041 (A840 sysmem-first) and 0042 (commit CPU time) add no ObjC test of their own:
#                                 0041's rule is tested by a8xx_perf_rules_test, 0042's switch reader is 0039's;
#                                 NATIVE_METAL_DISABLE_SIGNAL_FIFO=1 the off side of the mid-CB signal test (0043)
#
# Inputs: ./nm (NativeMetal with the patch series), $RUST, $SDK_PATH (scripts/select-xcode.sh). Logs: artifacts/nm.
set -euo pipefail

N="$PWD/nm"
W="$RUNNER_TEMP/objc-test"
logs="$PWD/artifacts/nm"
mkdir -p "$W" "$logs"

case "${1:-}" in
build)
    export CARGO_TARGET_DIR="$W/cargo"
    cargo "+$RUST" build --manifest-path "$N/Cargo.toml" -p native-metal-v2-ffi --features host-mock 2>&1 \
        | tee "$logs/objc-test-build.txt"
    ffi="$CARGO_TARGET_DIR/debug/libnative_metal_v2_ffi.a"
    test -s "$ffi"
    objc="$N/objc/NativeAdrenoMetalV2"
    pm4="$N/cpp/pm4-a740"
    cxx=(xcrun clang++ -std=c++20 -isysroot "$SDK_PATH" -Wall -Wextra -Wno-missing-field-initializers -Werror
         -DNM_V2_HOST_TEST=1 -DNM_V2_NO_AIR_COMPILER=1
         -I"$N/schema/include" -I"$pm4/include" -I"$pm4/third_party/mesa-registers/generated" -I"$objc"
         -I"$N/cpp/pm4-a8xx/include" -I"$N/cpp/pm4-a830/include")
    objs=()
    for f in ib_writer emitter sysmem_3d gmem_a740 ubwc_a740 descriptors_a740; do
        "${cxx[@]}" -c "$pm4/src/$f.cpp" -o "$W/$f.o" 2>&1 | tee -a "$logs/objc-test-build.txt"
        objs+=("$W/$f.o")
    done
    # The A8XX emitter instance + gen8 descriptors: the front end routes gen8 chips (NM_V2_MOCK_DEVICE=a840) there.
    for src in "$N"/cpp/pm4-a8xx/src/*.cpp "$N/cpp/pm4-a830/src/descriptors_a830.cpp"; do
        o="$W/a8_$(basename "$src" .cpp).o"
        "${cxx[@]}" -c "$src" -o "$o" 2>&1 | tee -a "$logs/objc-test-build.txt"
        objs+=("$o")
    done
    for src in "$objc/NativeAdrenoMetalV2.mm" "$objc/tests/nmv2_objc_runtime_test.mm"; do
        o="$W/$(basename "$src" .mm).o"
        "${cxx[@]}" -fobjc-arc -Wno-deprecated-declarations -c "$src" -o "$o" 2>&1 | tee -a "$logs/objc-test-build.txt"
        objs+=("$o")
    done
    xcrun clang++ -isysroot "$SDK_PATH" -F"$SDK_PATH/System/Library/PrivateFrameworks" "${objs[@]}" "$ffi" \
        -framework Foundation -framework Metal -framework IOSurface -framework IOKit -framework OSLog \
        -Wl,-weak_framework,IOGPU -o "$W/nmv2_objc_runtime_test" 2>&1 | tee -a "$logs/objc-test-build.txt"
    echo "built $W/nmv2_objc_runtime_test"
    ;;
run)
    label="${2:?label}"
    echo "NM_V2_MOCK_DEVICE=${NM_V2_MOCK_DEVICE:-<unset>}"
    set +e
    "$W/nmv2_objc_runtime_test" > "$logs/objc-test-$label.txt" 2>&1
    rc=$?
    set -e
    tail -n 60 "$logs/objc-test-$label.txt"
    echo "PASS lines: $(grep -c '^PASS' "$logs/objc-test-$label.txt" || true), exit $rc" | tee -a "$logs/objc-test-$label.txt"
    exit $rc
    ;;
*)
    echo "usage: $0 build | run <label>" >&2
    exit 2
    ;;
esac

// SPDX-License-Identifier: MIT
// nmftz: S15-14 step 2 (SURV15 FINDINGS, L1-09 / L1-10 / L1-11). Does the A840, driven through NativeMetal compute on macOS, flush
// half-precision denormals to zero, and is a half FMA fused? Smallest client: one Metal compute dispatch of one thread, six cases, text out.
//
// Source of the method (not code): yzddmr6/AdrenoMetal fix/half-native-division-range 7dd5b6f387 (a half-division case with exactly
// representable normal operands, divisors 32768 and 65504, 2.5-ulp bound) and fix/half-fma-native-precision 78f95ed32b (FMA whose product
// only survives when it is not rounded to half first). Operand values below are ours, written from the half format, and the hardware under
// test is our A840 (values come from the run, nothing is taken from another port). Step 1 (Vulkan float-controls on Turnip) is
// build/s16/G/nm/linux-busybox/src/turnip_runner.c:402-415 on the tablet's Arch boot and is a different boot from this one.
//
// Build (CI only, same recipe as nmm5 in the gpu-userland nm.yml "M5 test clients" step; ad hoc signed arm64e, 4 KiB code pages):
//   xcrun clang -target $TARGET -isysroot $SDK_PATH -std=c11 -O2 -fobjc-arc -Wall -Werror -Wno-deprecated-declarations \
//       -framework Foundation -framework Metal nmftz.m -o nmftz
// Run on the tablet in a RAM boot, read only (it writes nothing but stdout): `nmftz`. Exit 0 = ran, 3 = no Metal device, 4 = shader build failed.
// Output (one line per case, then one verdict line, all prefixed FTZ):
//   FTZ case=<name> got=0x<half bits> preserve=0x<half bits> flush=0x0000 -> preserved|flushed|other
//   FTZ-VERDICT subnormal-results <preserved|flushed|mixed>; fma <fused|unfused|n/a>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdint.h>
#include <string.h>

static const char *kSrc =
    "#include <metal_stdlib>\n"
    "using namespace metal;\n"
    // inputs come from buffers so the compiler cannot fold the arithmetic away; one result per case
    "kernel void ftz(device const half *a [[buffer(0)]], device const half *b [[buffer(1)]], device const half *c [[buffer(2)]],\n"
    "                device half *out [[buffer(3)]], uint i [[thread_position_in_grid]]) {\n"
    "    if (i != 0) return;\n"
    "    out[0] = a[0] * b[0];            // 1e-4 * 0.04 = 4e-6: below the smallest normal half (6.1035e-5)\n"
    "    out[1] = a[1] / b[1];            // 1 / 32768 = 3.05e-5 (subnormal half)\n"
    "    out[2] = a[2] / b[2];            // 1 / 65504 = 1.53e-5 (subnormal half)\n"
    "    out[3] = a[3] / b[3];            // 1 / 2 = 0.5, normal control: must be exact\n"
    "    out[4] = fma(a[4], b[4], c[4]);  // (1+2^-10)^2 - (1+2^-9) = 2^-20 fused, 0 when the product is rounded to half first\n"
    "    out[5] = a[5] * b[5];            // 2 * 3 = 6, normal control\n"
    "}\n";

typedef struct { const char *name; _Float16 a, b, c; _Float16 preserve; int subnormal; } ftz_case;

int main(void) {
    @autoreleasepool {
        id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
        if (!dev) { printf("FTZ no Metal device\n"); return 3; }
        printf("FTZ device %s\n", dev.name.UTF8String);
        // preserve = what a half-precision unit that keeps denormals returns (rounded to nearest even), computed in float on the CPU
        _Float16 one = (_Float16)1.0f, h1 = (_Float16)1.0e-4f, h2 = (_Float16)0.04f;
        _Float16 d32768 = (_Float16)32768.0f, d65504 = (_Float16)65504.0f;
        _Float16 e = (_Float16)(1.0f + 0x1p-10f), ce = (_Float16)(-(1.0f + 0x1p-9f));
        ftz_case cases[6] = {
            { "mul-1e-4-x-0.04",  h1,  h2,  0, (_Float16)((float)h1 * (float)h2), 1 },
            { "div-1-by-32768",   one, d32768, 0, (_Float16)(1.0f / 32768.0f), 1 },
            { "div-1-by-65504",   one, d65504, 0, (_Float16)(1.0f / 65504.0f), 1 },
            { "div-1-by-2-normal", one, (_Float16)2.0f, 0, (_Float16)0.5f, 0 },
            { "fma-cancel",       e,   e,   ce, (_Float16)0x1p-20f, 2 },
            { "mul-2-x-3-normal", (_Float16)2.0f, (_Float16)3.0f, 0, (_Float16)6.0f, 0 },
        };
        NSError *err = nil;
        id<MTLLibrary> lib = [dev newLibraryWithSource:[NSString stringWithUTF8String:kSrc] options:nil error:&err];
        if (!lib) { printf("FTZ shader build failed: %s\n", err.localizedDescription.UTF8String); return 4; }
        id<MTLComputePipelineState> ps = [dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"ftz"] error:&err];
        if (!ps) { printf("FTZ pipeline failed: %s\n", err.localizedDescription.UTF8String); return 4; }
        _Float16 ia[6], ib[6], ic[6], io[6];
        for (int k = 0; k < 6; k++) { ia[k] = cases[k].a; ib[k] = cases[k].b; ic[k] = cases[k].c; io[k] = (_Float16)0; }
        id<MTLBuffer> A = [dev newBufferWithBytes:ia length:sizeof ia options:MTLResourceStorageModeShared];
        id<MTLBuffer> B = [dev newBufferWithBytes:ib length:sizeof ib options:MTLResourceStorageModeShared];
        id<MTLBuffer> C = [dev newBufferWithBytes:ic length:sizeof ic options:MTLResourceStorageModeShared];
        id<MTLBuffer> O = [dev newBufferWithBytes:io length:sizeof io options:MTLResourceStorageModeShared];
        id<MTLCommandQueue> q = [dev newCommandQueue];
        id<MTLCommandBuffer> cb = [q commandBuffer];
        id<MTLComputeCommandEncoder> en = [cb computeCommandEncoder];
        [en setComputePipelineState:ps];
        [en setBuffer:A offset:0 atIndex:0]; [en setBuffer:B offset:0 atIndex:1];
        [en setBuffer:C offset:0 atIndex:2]; [en setBuffer:O offset:0 atIndex:3];
        [en dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
        [en endEncoding];
        [cb commit];
        [cb waitUntilCompleted];
        if (cb.status != MTLCommandBufferStatusCompleted) { printf("FTZ command buffer status %ld\n", (long)cb.status); return 4; }
        const _Float16 *out = (const _Float16 *)O.contents;
        int sub_pres = 0, sub_flush = 0, sub_other = 0, fma_fused = -1;
        for (int k = 0; k < 6; k++) {
            uint16_t got, pres;
            memcpy(&got, &out[k], 2);
            pres = 0; memcpy(&pres, &cases[k].preserve, 2);
            const char *v;
            if (got == pres) v = "preserved";
            else if (got == 0) v = "flushed";
            else v = "other";
            printf("FTZ case=%s got=0x%04x preserve=0x%04x flush=0x0000 -> %s\n", cases[k].name, got, pres, v);
            if (cases[k].subnormal == 1) { if (got == pres) sub_pres++; else if (got == 0) sub_flush++; else sub_other++; }
            if (cases[k].subnormal == 2) fma_fused = got == pres ? 1 : (got == 0 ? 0 : -1);
        }
        const char *sv = sub_other ? "mixed" : (sub_pres == 3 ? "preserved" : (sub_flush == 3 ? "flushed" : "mixed"));
        printf("FTZ-VERDICT subnormal-results %s; fma %s\n", sv, fma_fused == 1 ? "fused" : (fma_fused == 0 ? "unfused-or-flushed" : "n/a"));
        return 0;
    }
}

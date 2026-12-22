# Licence basis of the NativeMetal-derived material

This note records why the patch series under `patches/nativemetal-nm/` and `patches/mesa-iceland-nm/` and the `nm`
job of `.github/workflows/nm.yml` may be published here. Attribution, the MIT text and the BSD-2-Clause-Patent
text: `NOTICE`.

## NativeMetal licence change (11 Dec 2026): MIT to BSD-2-Clause-Patent

UniXNU/NativeMetal changed its licence from MIT to BSD-2-Clause-Patent in `e5173ec68f2c463487a3ce1cbcab948f3ac867e2`
(LICENSE, README.md, Cargo.toml, schema/rust/Cargo.toml) and `63cde7a7124578abee2db6201884507ca174a262` (SPDX
headers of 116 first-party files). Both licences are permissive and allow publishing modified source and binaries
with the copyright notice and licence text kept; BSD-2-Clause-Patent adds an express patent grant from each
contributor. The rules here are:

- Material taken from NativeMetal or a fork at a commit before `63cde7a`, or from a file whose SPDX line at the
  source commit is MIT, stays under MIT (every patch up to and including 0104, all taken before `63cde7a`).
- Material taken at or after `63cde7a`, or from a file whose SPDX line is `BSD-2-Clause-Patent`, is used under
  BSD-2-Clause-Patent. Its row below names the source commit and says "BSD-2-Clause-Patent"; the notice
  "Copyright (c) 2026, UniXNU contributors. All rights reserved." and the licence text are carried in `NOTICE`.
- Both licences are kept side by side; neither replaces the other. The fixed public NativeMetal commit the job
  fetches decides which licence the fetched upstream files carry; this repository still carries only patches.

## Why patch series and not vendored trees

The job fetches UniXNU/NativeMetal at its public commit `e6fc48081f8ccf01c17d11fe4aabb98128549158` and applies
`patches/nativemetal-nm/0001-0059` (no 0013 and 0023, see below) with `git am`, and it fetches Mesa at the public commit
`becd7d175819317c499b75eaa742529b4fb7a092` (branch `main`, since patch 0059; before, `staging/26.3` plus
`patches/mesa-iceland-nm/0001-0103` with `git am`), as this repository already does for Mesa and AdrenoMetal in its other workflows (fixed public commits
plus patches). This repository therefore carries only the changes, not the 194 upstream NativeMetal files or the Mesa
tree, and none of the upstream NativeMetal files that have no licence marking, with the one class of exception named
under "Mesa register files" below.

## The series since 8 Dec 2026 (rebase onto NativeMetal e6fc480)

NativeMetal moves from `f884d7e` to `e6fc48081f8ccf01c17d11fe4aabb98128549158`: upstream's merges of its pull requests 69
(47bc915: A750 optimisations, the AIR `sincos` lowering, the parallel MTLCompiler pool and sandboxed shader caches
of 078fad7, separate depth / stencil attachments; breezecz) and 70 (e6fc480: 21deec4, 5d76ba3, bb12492, 2312695,
3d30634, d611425 and their follow-ups, the commit path without the commitAndWaitUntilSubmitted stall, and 6a24ac4;
sheng / Jelly10086), all MIT. The series is re-made on it, every patch number kept:

| Patch | Now |
|---|---|
| 0013 | dropped: upstream bd92010 carries the same `air.sincos` / `sinpi` / `cospi` / `tanpi` / `modf` lowering |
| 0023 | dropped: upstream reads the method's parameter `desc` itself |
| 0043 | upstream 6a24ac4 is in the base; the patch keeps only its off switch, counters, log line and test |
| 0001-0046 others | the same changes, conflicts with upstream's new emitter, FFI, AIR and ObjC code resolved by hand; the Adreno 840 parts unchanged (0025 / 0046 FastSync, 0044 immediates, 0045 WindowServer sysmem) |
| 0047 | new, ours: gen8 keeps the f884d7e command stream under upstream's A7XX changes (HW VSC binning, UBWC sysmem demotion, A2D buffer copy, USE_VISIBILITY draws, GMEM epilogue IB2-skip / VPC_SO_OVERRIDE, per-pipeline SP_PS_OUTPUT_CONST, end-of-segment invalidate); files `cpp/pm4-a740/src/emitter.cpp`, `gmem_a740.cpp`, `ib_writer.cpp`, `sysmem_3d.cpp`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (each SPDX MIT) |
| 0048 | new: restores upstream's own `nm_v2_batch_write_timestamp` (8af4aeb) and `nm_v2_host_test_copy_last_frozen_batch` (11518e0), both by huanmeng, which bd92010 dropped, and the host-mock last-batch capture the second one reads (11518e0); `rust/native-metal-v2-ffi/src/lib.rs` (crate licence MIT) |
| 0049 | new: puts back upstream's own `-fno-exceptions` guards around the emitter's two try blocks (b9dfece, huanmeng), which bd92010 dropped; the bundle builds the emitter without C++ exceptions; `cpp/pm4-a740/src/emitter.cpp` (SPDX MIT) |
| 0050 | new: puts back nine host-test hooks of f884d7e (huanmeng, Jelly10086) that bd92010 dropped while upstream's ObjC++ runtime test still calls them, and the host-test branch of `NM_V2_HAS_AIR_REFLECTION_TYPES`; `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (SPDX MIT) |
| 0051 | new, ours: on gen8 the device keeps f884d7e's value for every device answer bd92010 changed on every chip (argument buffers Tier 2 / 2048 samplers, shader barycentrics, MTLGPUFamilyMetal3, extended XR10 / YUV formats, the >9 GiB working set); the runtime test checks per chip; `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (SPDX MIT) |
| 0052 | new, ours: on gen8 the purge of Volatile / Empty backing (buffers, textures, empty heaps) stays built in as in f884d7e, `NATIVE_METAL_ENABLE_VOLATILE_PURGE=0` turns it off; bd92010 made it opt-in on every chip and other chips keep that; the runtime test checks per configuration; `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (SPDX MIT) |
| 0053 | new, ours: on gen8 `NATIVE_METAL_SINGLE_SAMPLE` stays on by default as in f884d7e (bd92010 made it opt-in on every chip; `=0` gives real 2x/4x MSAA); on gen8 a slab-backed texture (bd92010's small linear textures) is not purged on Empty, as slab buffers are not; runtime test: test_r4 uses a texture above the slab limit, test_r7 checks the default on the A840 mock; `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (SPDX MIT) |
| 0054 | new, ours: gen8 turns on six of the A840's own features, each a switch read once (on by default on gen8, `=0` off; A7XX unchanged): NM_A840_D24S8, NM_A840_ASTC, NM_A840_ETC2, NM_A840_XR10 (BGR10_XR only), NM_A840_A2D_COPY, NM_A840_UBWC_DEPTH / NM_A840_UBWC_TEX; methods from Mesa Turnip (MIT) in the pinned mesa-iceland-nm tree (fd6_format_table.c, tu_image.cc, tu_clear_blit.cc, tu_cmd_buffer.cc); schema, Rust, C++ pm4 and `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (SPDX MIT) |
| 0055 | new, ours: gen8 offers 8x MSAA behind NM_A840_MSAA8 (on by default on gen8, `=0` off; A7XX unchanged): sample-count answer, creation gates for <=64 bpp, UBWC / TILED_6_3 layouts, MSAA_EIGHT, sysmem resolve, GMEM planner; methods from Mesa Turnip (MIT) in the pinned mesa-iceland-nm tree (tu_formats.cc, fd6_layout.c); C++ pm4, Rust metal-plan and `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (SPDX MIT) |
| 0056 | new, ours: gen8 answers YUV behind NM_A840_YUV (the live IOSurface biplanar 420F/420V/P010 path; extended answer follows that mapped set), the raised working set behind NM_A840_WORKINGSET (phys/2 capped at the kernel's 4 GiB per-connection VA window) and custom border colours behind NM_A840_BORDER (TPL1 table slots, BCOLOR packer, entry packer and BASE register emission; methods from Mesa Turnip (MIT) in the pinned mesa-iceland-nm tree: tu_sampler.cc, tu_util.h, tu_cmd_buffer.cc), plus the deferred encoder's LOD clamps routed through the sampler LOD helper; clamp-to-half-border stays NO (no such tex-clamp value); C++ pm4, Rust FFI, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` and its runtime test (SPDX MIT) |
| 0057 | new, ours: scheduled present defaults on for single-ring chips (A840 and A750) behind `NATIVE_METAL_SCHEDULED_PRESENT` (unset = chip default, `=0` off, `=1` on; the CPU_SYNC / POST_COMPLETE force-offs still win), adapted from the scheduled-present hunk of upstream PR #71 (MIT, open at the time); `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `cpp/pm4-a8xx/include/pm4_a8xx/descriptors_a8xx.h` and its runtime test (SPDX MIT) |
| 0058 | new, ours: gen8 hardware VSC binning behind `NM_A840_VSC` (`=0` restores the pre-0058 stream exactly): binning-pass begin/end templated on chip with the A8XX register values from Mesa Turnip in the pinned tree at the time (MIT; `tu6_emit_bin_size` / `update_vsc_pipe`), the OQ-VSC method adapted from upstream PR #71 (MIT, gen8-only: visibility-result skip in the binning IB, OQ gate dropped on gen8), `USE_VISIBILITY` on gen8 draws behind the same override shape A7XX uses; `cpp/pm4-a740/src/emitter.cpp`, `gmem_a740.cpp`, `sysmem_3d.cpp` and `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (SPDX MIT) |
| 0059 | new, ours: the Mesa pin moves from the mesa-iceland-nm tree to Mesa `main` at `becd7d175819` (27.0-devel), which contains the merged gen8/ir3 fixes the series carried (!46598, !47203, !47044, !46978; !47215 open at pin time, not included); vendored register files regenerated, NativeMetal's Mesa patches 0003-0005 refreshed for the new base, compiler revision strings updated; Mesa code MIT (see "Mesa" below) |
| 0031 (8 Dec fix) | the boot-word reader also serves upstream's new MSL library cache (078fad7), so it is built wherever that cache is (AIR compiler or host test) |

## The series from 6 to 7 Dec 2026 (rebase onto NativeMetal f884d7e, Mesa pin mesa-iceland-nm)

Until 5 Dec 2026 the series was 18 patches (0001-0017 and 0016b) on NativeMetal `b17c4b77bed15a6de105e2e8712ad1bd095e19e8`
with Mesa `85fda3b36405bcaea8bffc64aa4f2651dc90770d`. It is now 46 patches on `f884d7e` (upstream's merges of its
pull requests 65, 67 and 68 since `b17c4b7`). The same changes carry new numbers:

| Now | Before | What |
|---|---|---|
| 0001-0011 | 0001-0011 | unchanged in content, re-made on `f884d7e` (conflicts with upstream's new emitter and FFI code resolved by hand) |
| 0012 | new | ObjC: the three iPadOS-only OpenGL ES probe paths of upstream pull request 67 are compiled only when not macOS |
| 0013 | new | air-to-nir: `air.sincos` / `sinpi` / `cospi` / `tanpi` / `modf` (breezeczz/NativeMetal `f0899a2`, unchanged; `NOTICE` item 5) |
| 0014 | new | the Mesa pin moves to mesa-iceland-nm (see "Mesa" below) |
| 0015 | new | occlusion queries on gen8 (Adreno 840): upstream's pull request 68 wired for the A8XX emitter |
| 0016 | 0012 | gen8 cleans UCHE with CACHE_CLEAN, and before a CP read |
| 0017 | 0013 | CP_WAIT_FOR_ME before CP_MEMCPY |
| 0018 | 0014 | trim the shared VS + FS const file |
| 0019 | 0015 | accept ir3 branchstack 64, name the refusing check |
| 0020 | 0016 | the host test compares the gen8 texture descriptor at its own words (test only) |
| 0021 | 0016b | r7's staging pool check follows the texture's layout (test only) |
| 0022 | 0017 | the GPU status poll after a failed or timed-out wait, with its tests |
| 0023 | new | ObjC: the pass-level `openGLModeEnabled` probe of upstream pull request 67 reads the method's parameter `desc`; upstream names an undeclared `descriptor` there, so the file did not compile (run 47590434835) |
| 0024 | new | Adreno 840 only: a 1x pass with fewer than 5 draws and at most 512 x 512 pixels renders in sysmem; counter `a840_small=` in the `nmv2-pass-emit` line; off with `NATIVE_METAL_A840_SMALL_PASS_PIXELS=0` |
| 0025 | new | Adreno 840 only: FastSync barriers (cleans and invalidates behind one wait, cleans limited to dirty cache domains), a port of upstream pull request 69's A750 work; counter `a840_fsync=`; off with `NATIVE_METAL_DISABLE_FAST_SYNC=1` |
| 0026 | new | Adreno 840 only: owned colour render targets are UBWC surfaces (Mesa's one fdl6 layout; depth and non-target textures keep their layouts; imports and scanout stay linear); the A8XX texture descriptor gets its flag-buffer fields; off with `NATIVE_METAL_DISABLE_UBWC=1` |
| 0027 | new | Adreno 840 only: a 1x colour-only pass into UBWC targets renders in sysmem (the Adreno 750 rule, held to UBWC targets); counters `a840_ubwc=` and `a840_comp=` in the `nmv2-pass-emit` line; off with `NATIVE_METAL_DISABLE_A840_COMPOSITOR_SYSMEM=1` |
| 0028 | new | Adreno 840 only: sysmem passes with a depth target run with hardware LRZ (NativeMetal's A7XX route with the A8XX three-slice layout; the LRZ scratch buffer is 4 MiB on this chip); counter `a840_lrz=` in the `nmv2-pass-emit` line; off with upstream's `NATIVE_METAL_DISABLE_LRZ=1` |
| 0029 | new | every chip: the idle BO pools NativeMetal gives back on a memory-pressure event (transient, small-buffer slab, owned buffer / texture, IB pool) are counted: `bo_trim_n=` (events) and `bo_trim_b=` (bytes) at the end of the `nmv2-pass-emit` line (after patch 0028's `a840_lrz=`), one `nmv2-bo-trim` line per event; off with `NATIVE_METAL_DISABLE_BO_TRIM=1` (one process) or the boot-line word `nm-bo-trim=0` (every process) |
| 0030 | new | Adreno 840 only: the A2D clears of a sysmem pass (load action Clear, colour, depth and stencil) cover the render area, not the whole attachment, so passes the rules of 0024 / 0027 move to sysmem keep the pixels outside a partial render area (nm-gpubench `pass_fusion_matrix`, tablet case ubpx1); off with `NATIVE_METAL_DISABLE_A840_SYSMEM_CLEAR_AREA=1` |
| 0031 | new | every chip: the word `nm-disk-cache=0` on the boot line turns NativeMetal's disk shader caches off in every process (writable air-v3 / per-user dir, read-only system view, bundle seed dir and seed pack), as `NATIVE_METAL_DISABLE_DISK_CACHE=1` does for one process; read once from `kern.bootargs`, whole word, as patch 0029's `nm-bo-trim=0`; the `nmv2-air-cache` line ends with ` diskoff=1` when the word is seen; without it nothing changes |
| 0032 | new | every chip: the AIR compiler revision (the disk shader cache's key and every cache file's header) ends `+iceland-<build tag>`, the sha256-12 `scripts/nm-build-tag.py` takes over `NM_COMMIT`, the Mesa pin and both patch series (nm.yml passes it as `NM_ICELAND_BUILD_TAG`; air-to-nir does not compile without it), so entries of an older series miss and are compiled again (tablet cases fpsxall / nocache1); the `nmv2-air-cache` line ends ` rev=<tag>`; host test `test_air_cache_tag.cpp` |
| 0033 | new | Adreno 840 only: the small-pass (0024) and compositor (0027) rules take only a pass that sets no viewport or scissor, as every upstream sysmem rule does (`!has_scissor_cmd`); a scissored pass (a partial repaint) stays in GMEM under the scissor-union clip; the off switches are unchanged; host test cases in `a8xx_perf_rules_test.cpp` |
| 0034 | new | every chip: `NATIVE_METAL_DISABLE_GMEM_SCISSOR_CLIP=1` turns NativeMetal's GMEM scissor-union clip off (diagnosis); without it nothing changes (the clip's 16 x 4 alignment and UBWC block widening are Mesa's for the Adreno 840 too); host test mode `clip-off` |
| 0035 | new | Adreno 840 only: FastSync (0025) is off by default, as upstream; `NATIVE_METAL_ENABLE_FAST_SYNC=1` turns it on, `NATIVE_METAL_DISABLE_FAST_SYNC=1` still wins; host test modes `fsync-on`, `fsync-refused` |
| 0036 | third-party | every chip: `nm_v2_batch_has_write_to` asks the registry whether two views of a shared buffer slab overlap instead of comparing their roots (Allenwdk_NativeMetal `7f6c569`, its Rust part only, under its author's own From: and Date: lines); its test |
| 0037 | new | every chip: a texture BO taken back out of the owned BO pool is re-initialised like a fresh BO, Private / Memoryless render targets included (upstream's "R7 Fix 2" skipped the zeroing for them): TILE6_3 and linear BOs zeroed, the CPU's lines of the range cleaned and invalidated (UBWC too), whatever the kernel's OwnedCoherent answer; the method of zus12873/NativeMetal `ddfac71` (`NOTICE` item 15); counters `pool_ri=` `pool_ri_b=` `pool_stale=` at the end of the `nmv2-pass-emit` line (after `bo_trim_b=`) and a low-rate `nmv2-pool-reinit` line; off with `NATIVE_METAL_DISABLE_POOL_REINIT=1` (one process) or the boot-line word `nm-pool-reinit=0` (every process), which is upstream's behaviour; host test `test_prst_pool_reinit_zeroes_recycled_textures` |
| 0038 | new | Adreno 840 only: in a sysmem pass a draw whose pipeline reads the attachments it renders to (Metal framebuffer fetch) waits behind CCU_CLEAN_COLOR, CCU_CLEAN_DEPTH, CACHE_INVALIDATE7, CCU_RESOLVE_CLEAN, CP_WAIT_MEM_WRITES, CP_WAIT_FOR_IDLE and CP_WAIT_FOR_ME; GMEM passes unchanged; the method of lenzhang/UniXNU-xiaomipad8pro's Turnip patch 0007 (`NOTICE` item 16); `NATIVE_METAL_FB_FETCH_DRAIN=2` drains every draw of such a pass, `=0` (one process) or the boot-line word `nm-fbfetch-drain=0` (every process) is the stream before 0038; `NATIVE_METAL_FB_FETCH_SPM=1` (diagnosis) tries single_prim_mode FLUSH_PER_OVERLAP there, the default stays FLUSH_PER_OVERLAP_AND_OVERWRITE as in Mesa main (Mesa merge request 28597, commit `2890a0615ef2`, kept it for rasterization-order access and is not in Mesa main); a low-rate `nmv2-fbfetch-drain` line and `fbd=` at the end of the `nmv2-pass-emit` line (after `pool_stale=`); host test modes `fbd-off`, `fbd-all`, `fbd-spm` |
| 0039 | new | Adreno 840 only: every render-encoder memory barrier is a full drain: a fragment -> fragment render-target barrier (`-textureBarrier`, RenderBox's read-back barrier) goes to the planner as a general barrier, so its pass is downgraded to sysmem and the barrier cleans the colour and depth CCU, the blit cache and UCHE, waits, then invalidates (upstream's OPT-NM1 sent it framebuffer-fetch only: GMEM kept, WFI + UCHE invalidate); the method of lenzhang/UniXNU-xiaomipad8pro's frontend 0002 (`NOTICE` item 17); counted and logged as `nmv2-rb-drain on= barriers= rt=`; off with `NATIVE_METAL_DISABLE_RB_DRAIN=1` (one process) or the boot-line word `nm-rb-drain=0` (every process), which is upstream's behaviour; host test `test_nmx_rb_drain_counts_render_barriers` |
| 0040 | new | every chip: GPU buffer writes are sealed into an earlier segment before a later render pass of the same batch (an unaligned UBO in the pass that reads such a buffer took `NM_EMIT_ERR_INVALID_ALIGNMENT`), a segment waits for its fence before the next segment's submit-time UBO copies, and residency-set leases are applied at commit to every segment; the ObjC part of Allenwdk_NativeMetal `7f6c569` (`NOTICE` item 14; its Rust part is 0036), adapted; counted and logged as `nmv2-seal-writes seals= ubo_waits= rs_commit=`; off with `NATIVE_METAL_DISABLE_SEAL_WRITES=1` (one process) or the boot-line word `nm-seal-writes=0` (every process), which is upstream's behaviour; host test `test_nmx_seal_writes_before_render_pass` |
| 0041 | new | Adreno 840 only: after the compositor (0027) and small-pass (0024) rules, every 1x pass the early pass-mode block may take (no framebuffer fetch, no raster-order feedback) with a persistent colour target and no transient colour or memoryless depth renders in sysmem; built in for passes that set no viewport or scissor (0033's rule), scissored ones too with `NATIVE_METAL_A840_SYSMEM_FIRST=2`; scissored passes left in GMEM are counted; logged as `nmv2-sysmem-first mode= passes= scissor_gmem= gmem= sysmem= submits=`; off with `NATIVE_METAL_A840_SYSMEM_FIRST=0` (one process) or the boot-line word `nm-sysmem-first=0` (every process); host test `a8xx_perf_rules_test` (modes first-off, first-2) |
| 0042 | new | every chip: the CPU time of each commit (import seeds, plan, PM4 emit, kernel submit) is counted per process and logged as `nmv2-commit-time on= commits= mean_us= max_us= over2ms= over8ms=` at the `nmv2-pass-emit` cadence; off with `NATIVE_METAL_DISABLE_COMMIT_TIME=1` (one process) or the boot-line word `nm-commit-time=0` (every process) |
| 0043 | new | every chip: a split segment's event signals (`-encodeSignalEvent:` between encoders) run through `-_dispatchCompletion:` (the realtime completion executor in WindowServer), FIFO with the command buffers' completion work, as upstream NativeMetal 6a24ac4; counted and logged as `nmv2-signal-fifo on= routed= direct= rt=` at the `nmv2-pass-emit` cadence; off with `NATIVE_METAL_DISABLE_SIGNAL_FIFO=1` (one process) or the boot-line word `nm-signal-fifo=0` (every process); ObjC host test `test_a7w_mid_cb_signal_fifo` |
| 0044 | new | Adreno 840 only: the shader's immediates are stored to their const registers by the shader preamble (Mesa `ir3_imm_const_to_preamble`, through the new compiler option `imm_consts_via_preamble` of `nm/patches/0005`) instead of a `CP_LOAD_STATE6` `ST6_CONSTANTS` upload, the way Mesa's A840 properties (`load_shader_consts_via_preamble`) load them in Turnip; the disk-cache key carries it; logged once as `nmv2-imm-preamble on=`; off with `NATIVE_METAL_DISABLE_IMM_PREAMBLE=1` (one process) or the boot-line word `nm-imm-preamble=0` (every process) |
| 0045 | new | Adreno 840 only: WindowServer asks every render pass in sysmem, the shape of upstream's diagnostic switch `NATIVE_METAL_FORCE_SYSMEM=1` (which keeps its meaning in every process) that the tablet run t2sys gave WindowServer through the kernel's `exec_env` word (late swaps 541 -> 184, GPU busy -29 %); framebuffer-fetch passes included (they take 0038's drain); other processes and chips unchanged; logged as `nmv2-force-sysmem on=` at the `nmv2-pass-emit` cadence; off with `NATIVE_METAL_DISABLE_A840_FORCE_SYSMEM=1` (one process) or the boot-line word `nm-force-sysmem=0` (every process); host test `a8xx_perf_rules_test` (scissored UBWC passes asked in sysmem clear their render area) |
| 0046 | new | Adreno 840 only: FastSync (0025) is built in, as upstream runs it by default since its pull request 69 was merged (47bc915) and as Turnip's `tu6_emit_flushes` waits once on A8XX; logged as `nmv2-fast-sync on= barriers=` at the `nmv2-pass-emit` cadence; off with `NATIVE_METAL_DISABLE_FAST_SYNC=1` (one process, upstream's switch) or the boot-line word `nm-fast-sync=0` (every process); `NATIVE_METAL_ENABLE_FAST_SYNC` (0035) is no longer read; host test modes `fsync-off`, `fsync-refused` |

Patches 0009-0011 (gen8 descriptors and emitter fixes, the A840 live route, the ObjC A840 path) add only files with an
SPDX MIT line and change files already in the series or carrying an SPDX MIT line / an MIT crate licence; register and
packet facts in them are cited from Mesa / Turnip (MIT), and they reuse Elden's MIT `pm4-a830` packers already carried
by patch 0001.

The new patches and the Mesa / Turnip facts they follow (named in comments, no text copied):

| Patch | Files | Basis |
|---|---|---|
| 0012 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (SPDX MIT) | ours: a `TARGET_OS_OSX` condition around three upstream lines |
| 0013 | `cpp/air-to-nir/src/air_to_nir.cpp` (SPDX MIT) | the same file of breezeczz/NativeMetal `f0899a2`, which carries the SPDX MIT line |
| 0014 | 22 files: see "Mesa" below | Mesa (MIT) and Elden (MIT) |
| 0015 | `cpp/pm4-a740/src/emitter.cpp`, `sysmem_3d.cpp`, `cpp/pm4-a8xx/include/pm4_a8xx/a8xx_instance.h`, `pm4_a8xx_cabi.h`, `cpp/pm4-a8xx/tests/pm4_batch_to_rd_chip.cpp`, `rust/metal-plan/examples/emit_oq_batch.rs` (new) (each SPDX MIT) and `rust/native-metal-v2-ffi/src/lib.rs` (MIT crate) | Turnip's `emit_counter_barrier` on A8XX (WFI + CP_BARRIER after the closing ZPASS_DONE) and `tu7_wait_for_rb_done` (RB_DONE_TS to an on-chip slot, CP_WAIT_REG_MEM, clear) |
| 0016 | `cpp/pm4-a740/src/emitter.cpp`, `ib_writer.cpp` | the event Turnip emits for the same barrier on this chip |
| 0017 | `cpp/pm4-a740/src/emitter.cpp` | packet ordering, measured on the device |
| 0018 | `cpp/air-to-nir/` (5 files), `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` | `ir3_trim_constlen`, `key.safe_constlen` |
| 0019 | `cpp/pm4-a740/` (5 files), `cpp/pm4-a8xx/tests/a8xx_pipe_limits_test.cpp` (new) | `ir3_shader_branchstack_hw` (maximum 64, 7-bit field) |
| 0020 | `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` | `a8xx_descriptors.xml`: the VA is words 0 / 1 of `A8XX_TEX_MEMOBJ` |
| 0021 | the same test file | none: it states what our own driver does on gen8 (no UBWC, so no staging BO for a linear target) |
| 0022 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `NativeMetalV2FFI.h`, `tests/nmv2_objc_runtime_test.mm` (each SPDX MIT), `rust/native-metal-v2-ffi/src/lib.rs` (MIT crate) | none: it reads the status record our own kernel answers |
| 0023 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (SPDX MIT) | ours: one identifier in two upstream lines |
| 0024 | `cpp/pm4-a740/src/emitter.cpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (new) (each SPDX MIT) | Turnip's autotuner default for small render passes (`tu_autotune.cc`: fewer than 5 draw calls stay on sysmem; Mesa merge requests 12128, commit `f14cae43ac45`, and 37802, commit `77835f6c21b3`); the area limit is ours |
| 0025 | `cpp/pm4-a740/src/ib_writer.cpp`, `include/pm4_a740/ib_writer.hpp`, `src/emitter.cpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, the same test file (each SPDX MIT) | UniXNU/NativeMetal pull request 69, commit `bd92010` (`ib_writer.cpp` / `ib_writer.hpp` there carry the SPDX MIT line; `NOTICE` item 6), ported and narrowed for gen8; the event order is Turnip's `tu6_emit_flushes` |
| 0026 | `cpp/pm4-a8xx/src/descriptors_a8xx.cpp`, `include/pm4_a8xx/descriptors_a8xx.h`, `rust/native-metal-v2-ffi/src/lib.rs`, `rust/backend-xnu-adreno/src/lib.rs`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `cpp/pm4-a8xx/tests/a8xx_desc_route_test.cpp`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (each SPDX MIT) | Mesa `fd6_layout.c` (one fdl6 UBWC layout for a6xx..a8xx) and `fd6_view.cc` (`fdl6_view_init`, `CHIP >= A8XX`: the flag-buffer fields of `A8XX_TEX_MEMOBJ`); NativeMetal's own A7XX UBWC route; the chip's UBWC mode is a fact from the Linux kernel (`ubwc_config.c`, `a8xx_gpu.c`), not carried (`NOTICE` item 7) |
| 0027 | `cpp/pm4-a740/src/emitter.cpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (each SPDX MIT) | NativeMetal's Adreno 750 pass rule in the same file (commit `795f122`, pull request 64), held to UBWC colour-only passes; UniXNU-caihong read as a second example, nothing carried (`NOTICE` item 7) |
| 0028 | `cpp/pm4-a740/src/sysmem_3d.cpp`, `src/emitter.cpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `rust/native-metal-v2-ffi/src/lib.rs`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `tests/a8xx_live_route_test.cpp` (each SPDX MIT) | NativeMetal's own A7XX LRZ route (commit `c2df896`); the A8XX layout values of Mesa `freedreno_lrz_layout.h`, `freedreno_lrz.h`, `freedreno_devices.py` and the slice-pitch register of `tu_lrz.cc` (Mesa merge requests 45918 and 46456), computed, no text taken; UniXNU-caihong read as a second example, nothing carried (`NOTICE` item 8) |
| 0029 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/NativeMetalV2FFI.h`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm`, `rust/native-metal-v2-ffi/src/lib.rs` (the three ObjC files SPDX MIT, the Rust file under the workspace MIT crate licence) | ours, around NativeMetal's own memory-pressure handler; the method is also Turnip's darwin back end's (UniXNU/UniXNU `caffd5d`, `b624df5`: `tu_knl_darwin.cc`, SPDX MIT), read as the reference, nothing carried (`NOTICE` item 9) |
| 0030 | `cpp/pm4-a740/src/sysmem_3d.cpp`, `include/pm4_a740/ib_writer.hpp`, `src/emitter.cpp`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (each SPDX MIT) | Turnip's `clear_sysmem_attachment` (`tu_clear_blit.cc`: the clear coordinates are the render area), followed, no text taken; NativeMetal (`f884d7e`) and UniXNU-caihong clear the whole attachment and keep scissored passes out of sysmem, read only (`NOTICE` item 10) |
| 0031 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (SPDX MIT) | ours: patch 0029's boot-word reader applied to NativeMetal's own `NATIVE_METAL_DISABLE_DISK_CACHE` sites; no third-party text |
| 0032 | `cpp/air-to-nir/include/air_to_nir/compiler_revision.h`, `cpp/air-to-nir/tests/test_air_cache_tag.cpp` (new, SPDX MIT), `cpp/air-to-nir/src/air_to_nir_cabi.cpp`, `cpp/air-to-nir/tests/test_air_v6_unit.cpp`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (each SPDX MIT) | ours; the hand-bumped revision string is upstream's own method (NativeMetal `f884d7e` `kRevision`), made automatic; no third-party text |
| 0033 | `cpp/pm4-a740/src/emitter.cpp`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (each SPDX MIT) | ours; the condition is upstream NativeMetal's own (`f884d7e`, the early pass-mode block); no third-party text |
| 0034 | `cpp/pm4-a740/src/emitter.cpp`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (each SPDX MIT) | ours; Mesa's `freedreno_dev_info.py` / `fd6_layout.c` read as facts (MIT), no text copied |
| 0035 | `cpp/pm4-a740/src/ib_writer.cpp`, `include/pm4_a740/ib_writer.hpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (each SPDX MIT) | ours; no third-party text |
| 0036 | `rust/native-metal-v2-ffi/src/lib.rs`, `rust/metal-plan/src/resource.rs` (NativeMetal, MIT) | Allenwdk_NativeMetal (https://github.com/Allenwdk/NativeMetal) branch `feat/a735-bringup` commit `7f6c56959904b37b8bbd35d2dfce3f6d0ca7c4d9` by allenwdk, a NativeMetal fork under NativeMetal's MIT licence; NOTICE item 14 |
| 0037 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (each SPDX MIT) | ours, porting the method of zus12873/NativeMetal (https://github.com/zus12873/NativeMetal) branch `fix/a740-reinit-recycled-owned-textures` commit `ddfac717081bb8f235d9b088409571996f509102` by huanmeng, a NativeMetal fork under NativeMetal's MIT licence (its `.mm` carries the SPDX MIT line, its `Cargo.toml` `license = "MIT"`); its Rust half is already upstream's; no text of it beyond the memset lines upstream already has; NOTICE item 15 |
| 0038 | `cpp/pm4-a740/src/emitter.cpp`, `src/ib_writer.cpp`, `src/sysmem_3d.cpp`, `include/pm4_a740/ib_writer.hpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (each SPDX MIT) | ours, porting the method of lenzhang/UniXNU-xiaomipad8pro (https://github.com/lenzhang/UniXNU-xiaomipad8pro) `tooling/metal/turnip-a830/mesa/0007-turnip-darwin-sysmem-feedback-flush.patch` at `main` `f51637c958803f52154330481d36028d84bba618` (added in `ed90a049` by Leo Zhang), a Mesa / Turnip patch whose own text states "MIT, as the files" (the repository as a whole is GPL-2.0-or-later; nothing else of it is used); its event list is Turnip's `tu6_emit_flushes` order with `fd_gpu_events<A7XX+>` (Mesa, MIT), the event numbers are our generated `adreno_pm4.xml.h` (variants `A7XX-`); the single-prim mode facts are Mesa main's `tu6_emit_prim_mode_sysmem` (`c4eb475c289b`) and Mesa merge request 28597 commit `2890a0615ef2` (MIT); no text copied; NOTICE item 16 |
| 0039 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (each SPDX MIT) | ours, porting the method of lenzhang/UniXNU-xiaomipad8pro (https://github.com/lenzhang/UniXNU-xiaomipad8pro) main `f51637c958803f52154330481d36028d84bba618`, file `tooling/metal/turnip-a830/frontend/0002-frontend-render-barrier-policy.patch` (added in `ed90a049` by Leo Zhang; the directory's `LICENSE` is MIT, "Copyright (c) 2026 NativeMetal contributors", the patch says "MIT, as the file"); no text of it; NOTICE item 17 |
| 0040 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (each SPDX MIT) | ours, adapting the `NativeAdrenoMetalV2.mm` hunks of Allenwdk_NativeMetal (https://github.com/Allenwdk/NativeMetal) branch `feat/a735-bringup` commit `7f6c56959904b37b8bbd35d2dfce3f6d0ca7c4d9` by allenwdk (a NativeMetal fork under NativeMetal's MIT licence; its `.mm` carries the SPDX MIT line): the seal flag and its setters, the seal before a render pass, the next-segment wait, the deferred residency leases (a `Co-Authored-By:` line names allenwdk); left out its Apple3 / XR10 answers, its air-to-nir change and its diagnostics; NOTICE item 14 |
| 0041 | `cpp/pm4-a740/src/emitter.cpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (each SPDX MIT) | ours; the method of Turnip's autotuner default (`tu_autotune.cc`, Mesa merge request 37802, as 0024) and of NativeMetal's Adreno 750 rule (upstream pull request 64, as 0027), widened to every persistent target; framebuffer-fetch passes kept in GMEM as Mesa merge request 15106 and yzddmr6/onepluspad-2pro-macos patch 0046 (MIT) do; no third-party text |
| 0042 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (SPDX MIT) | ours |
| 0043 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (each SPDX MIT) | the change of UniXNU/NativeMetal 6a24ac4 by Jelly10086 (MIT, branch `pr/sheng-mc120-nmv2-coherent-perf`: `dispatch_async(st->_completionQueue, ...)` -> `[st _dispatchCompletion:...]`), with this project's switch, counters and log line; its test case adapted to this tree's runtime test; credited with a Co-Authored-By: line (NOTICE item 19) |
| 0044 | `cpp/air-to-nir/include/air_to_nir/air_to_nir_cabi.h`, `cpp/air-to-nir/src/air_to_nir_cabi.cpp`, `cpp/air-to-nir/src/air_cache.cpp`, `cpp/air-to-nir/src/ir3_pipeline.cpp`, `cpp/air-to-nir/tests/test_air_cache_tag.cpp`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (each SPDX MIT); new `nm/patches/0005-ir3-immediates-stored-by-the-preamble-option.patch`, a patch to Mesa's `src/freedreno/ir3/ir3_compiler.h` and `ir3_preamble.c` (Mesa, MIT) | this project's own change; the direction (gen8 immediates in the preamble) as filipnavara/UniXNU asteroids-resync 4b41aac01a and breezecz's A750 b9c9743 (NativeMetal pull request 69), named in the commit message; no code taken from either |
| 0045 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (each SPDX MIT) | ours; the default is upstream NativeMetal's own switch `NATIVE_METAL_FORCE_SYSMEM` (f884d7e, item 1) given to WindowServer on the A840; the method of Turnip's sysmem preference (`tu_autotune.cc`, Mesa merge request 37802, as 0024) and of NativeMetal's Adreno 750 rule (upstream pull request 64, as 0027); no third-party text |
| 0046 | `cpp/pm4-a740/src/ib_writer.cpp`, `src/emitter.cpp`, `include/pm4_a740/ib_writer.hpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` (each SPDX MIT) | ours; changes the default of the port of `NOTICE` item 6 to upstream's (pull request 69 merged as 47bc915: on unless `NATIVE_METAL_DISABLE_FAST_SYNC`); the gen8 method is Turnip's `tu6_emit_flushes` (Mesa, MIT, item 3); no third-party text |

The number 0012 of the old series was first used on 5 Dec 2026 for a patch that built the bundle without the real-time
executors. That patch was withdrawn the same day (see ChangeWord below).

## W12 patches 0145-0152 (18 Dec 2026, from UniXNU/NativeMetal pull request 74 and later)

All are taken from upstream commits after `63cde7a`, from files whose SPDX line is `BSD-2-Clause-Patent`, so they are
used under BSD-2-Clause-Patent (`NOTICE` item 26). Our base files keep their MIT headers. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0145 G02 | `objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm` | method of ade6b0b (`_signalFromGpuOrCpu`), BSD-2-Clause-Patent |
| 0146 G08 | `schema/command_batch.schema`, `schema/include/.../command_batch.h`, `schema/rust/src/command_batch.rs`, `schema/tests/schema_layout_test.cpp` | ABI layout of f4e09e78 (binning-VS payload, pass and link flags), BSD-2-Clause-Patent |
| 0147 G21 | `cpp/air-to-nir/include/air_to_nir/air_to_nir_cabi.h`, `cpp/air-to-nir/src/ir3_pipeline.cpp` | reflection bits of f4e09e78 (renumbered to 25-27), BSD-2-Clause-Patent; the 3D-image rule is Mesa's `ir3_cs_z_column_order` (MIT) |
| 0148 G11 | `cpp/pm4-a740/include/pm4_a740/ib_writer.hpp`, `cpp/pm4-a740/src/ib_writer.cpp`, `cpp/pm4-a740/src/sysmem_3d.cpp`, `.mm` | WFI dedup of c546e5d6, BSD-2-Clause-Patent |
| 0149 G16 | `.mm` | fixed-priority submit thread of ade6b0b, BSD-2-Clause-Patent |
| 0150 G19 | `.mm` | reused reference lists, pass scratch and profiler buckets of 3706d81e, BSD-2-Clause-Patent |
| 0151 G10 | `ib_writer.hpp`, `ib_writer.cpp`, `cpp/pm4-a740/src/emitter.cpp`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `.mm` | present-only short IB of f4e09e78, BSD-2-Clause-Patent; A840 (gen8) only |
| 0152 G26 | `emitter.cpp`, `cpp/pm4-a740/include/pm4_a740/pm4_a740_cabi.h`, `rust/native-metal-v2-ffi/src/lib.rs`, `a8xx_perf_rules_test.cpp`, `.mm` | pass-profiler entry kinds of f4e09e78, BSD-2-Clause-Patent; default off |

## W3 patches 0153-0156 (18 Dec 2026, from UniXNU/NativeMetal pull request 74)

Same basis as W12 (`NOTICE` item 27): upstream commits after `63cde7a`, files with an SPDX `BSD-2-Clause-Patent`
line, used under BSD-2-Clause-Patent. Our base files keep their MIT headers. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0153 G18 | `.mm` | small heap render target TILED_6_3 rule of f4e09e78, BSD-2-Clause-Patent; gen8 threshold from our UBWC layout |
| 0154 G13 | `.mm` | per-command-buffer GPU UBO staging BO and per-pass dedup of ade6b0b5 / 093bd685, BSD-2-Clause-Patent |
| 0155 G13 | `rust/metal-plan/src/batch_builder.rs`, `rust/native-metal-v2-ffi/src/lib.rs` | tests for the staging copies of 093bd685, BSD-2-Clause-Patent |
| 0156 G12 | `cpp/pm4-a740/src/ib_writer.cpp`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `.mm` | clean-before-invalidate guards of f4e09e78, BSD-2-Clause-Patent; A840 barrier body only; Turnip flush model (Mesa, MIT) method |

G25 (UBWC attachment layer / plane fields of f4e09e78 and their gen8 consumer) is not in this series: no texture
creation path makes a multi-layer or mipmapped UBWC render target yet, so nothing would set the fields and its off
word would be dead. It waits for that creation-side producer.

## W4 patches 0157-0160 (18 Dec 2026, from UniXNU/NativeMetal pull requests 74 and 75)

Basis `NOTICE` item 28: commits cd6ba94c (#74) and 3706d81e (#75); every file used (`ir3_pipeline.cpp`,
`air_to_nir_cabi.cpp`, `air_cache.cpp`, `air_to_nir_cabi.h`, `NativeAdrenoMetalV2.mm`) carries an SPDX
`BSD-2-Clause-Patent` line at those commits and is used under BSD-2-Clause-Patent. Our base files keep their MIT
headers. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0157 G22 | `cpp/air-to-nir/src/ir3_pipeline.cpp`, `air_cache.cpp`, `.mm` | LICM filters and spill / wave fallback of cd6ba94c, BSD-2-Clause-Patent; Mesa `nir_opt_licm` (MIT) as shipped at the pin |
| 0158 G23 | `ir3_pipeline.cpp`, `air_to_nir_cabi.cpp`, `air_cache.cpp`, `.mm` | nosalu compiler pair and W64 occupancy retry of cd6ba94c, BSD-2-Clause-Patent; thresholds from Mesa a8xx_gen2 props (MIT) at the pin |
| 0159 G24 | `ir3_pipeline.cpp`, `air_to_nir_cabi.h`, `air_cache.cpp`, `cpp/pm4-a740/include/pm4_a740/ib_writer.hpp`, `cpp/pm4-a740/src/emitter.cpp`, `.mm` | CS 3D-image reflection use of cd6ba94c, BSD-2-Clause-Patent; Mesa 38c71656 / be1c9063 launch-order rule (MIT) method |
| 0160 G17 | `.mm` | WindowServer finishExternalUpdate drain and rt-submit offload of 3706d81e, BSD-2-Clause-Patent; default off |

G14 (unlocked submit) and G15 (lock-free prepare_batch) are not in this series: on our FFI an unlocked kernel
submit leaves the batch's leases unregistered between prepare and the fence bind, so a concurrent destroy could
free a BO the submit uses; upstream closes that with G15's fused resolve + pin, which is a large rewrite of
`rust/native-metal-v2-ffi/src/lib.rs` and `rust/metal-plan`. Both wait for that port.

## W5 patch 0161 (19 Dec 2026, from UniXNU/NativeMetal pull request 74)

Basis `NOTICE` item 29: commits f4e09e78 and 76d563d0 (#74); the files used (`cpp/pm4-a740/src/sysmem_3d.cpp`,
`cpp/pm4-a740/src/ib_writer.cpp`) carry an SPDX `BSD-2-Clause-Patent` line at those commits and are used under
BSD-2-Clause-Patent, methods only. Our base files keep their MIT headers. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0161 G27 | `cpp/pm4-a740/src/sysmem_3d.cpp`, `gmem_a740.cpp`, `cpp/pm4-a740/include/pm4_a740/ib_writer.hpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `.mm` | sysmem generic clear and pre / post clear sync of f4e09e78, `generic_clear_rect_aligned` of 76d563d0, BSD-2-Clause-Patent; Mesa `tu7_generic_layer_clear` / `tu_emit_resolve_group` (MIT) method; default off |

G28 (stripped binning VS) is in the W7 patches 0166-0168 below, with pull request 73's binning-pass state
ported first. G29 (concurrent binning) is not in this series: at the pinned Mesa commit concurrent binning is
the driconf option `tu_allow_concurrent_binning`, off by default for every chip ("regresses performance on
desktop games"), and no a8xx_gen2 property turns it on.

## W6 patches 0162- (19 Dec 2026, from UniXNU/NativeMetal pull request 74)

Basis `NOTICE` item 30: commit 093bd685 (#74). The files used (`rust/metal-plan/src/resource.rs`,
`rust/metal-plan/src/batch_builder.rs`, `rust/native-metal-v2-ffi/src/lib.rs`) carry an SPDX
`BSD-2-Clause-Patent` line at that commit, and the workspace `Cargo.toml` there declares
`license = "BSD-2-Clause-Patent"`. They are used under BSD-2-Clause-Patent, methods only. Our base files keep
their MIT terms. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0162 G15 1/2 | `rust/metal-plan/src/resource.rs`, `batch_builder.rs`, `lib.rs` (tests) | `resolve_and_pin_leases_with_scratch`, `pin_and_snapshot_with_scratch`, `RegistryView::Snap`, `pending_cache_prep`, `unpin_prepared_leases` of 093bd685 (method; ours is a snapshot `ResourceRegistry`, not a view enum) |
| 0163 G15 2/2 | `rust/native-metal-v2-ffi/src/lib.rs`, `rust/metal-plan/src/{resource,batch_builder}.rs`, `objc/NativeAdrenoMetalV2/NativeMetalV2FFI.h`, `.mm` | Phase 1a/1b/1c split of `prepare_batch_impl` and pinned commit of 093bd685 (method); default off |
| 0164 G14 1/2 | `rust/backend-xnu-adreno/src/lib.rs`, `rust/backend-xnu-adreno/src/transport.rs` | the submission split around the kernel call and `call_tunnel_raw` of 093bd685 (each file SPDX `BSD-2-Clause-Patent` there; method); its unlocked BO alloc/free and CPU map not taken |
| 0165 G14 2/2 | `rust/native-metal-v2-ffi/src/lib.rs`, `objc/NativeAdrenoMetalV2/NativeMetalV2FFI.h`, `.mm` | the dedicated submit mutex and the call without the device lock of 093bd685 (method), with this project's lease pinning across the window; default off |

NOTICE item 31 covers 0164-0165 (same commit and licence).

## W7 patches 0166- (19 Dec 2026, from UniXNU/NativeMetal pull requests 73 and 74)

Basis `NOTICE` item 32.
- Commits e82098e7 and ff59e207 (#73) are not descendants of the licence change 63cde7a7. Their
  `cpp/pm4-a740/src/emitter.cpp`, `sysmem_3d.cpp`, `gmem_a740.cpp` and `NativeAdrenoMetalV2.mm` carry SPDX `MIT`
  there, and the workspace `Cargo.toml` declares `license = "MIT"`. They are used under MIT.
- Commits cd6ba94c and 093bd685 (#74): the air-to-nir sources, `NativeAdrenoMetalV2.mm` and
  `rust/native-metal-v2-ffi/src/lib.rs` carry SPDX `BSD-2-Clause-Patent` at the pull request head. They are used
  under BSD-2-Clause-Patent.

All of it is methods only. Our base files keep their MIT terms. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0166 G28 1/3 | `cpp/pm4-a740/src/{emitter,sysmem_3d}.cpp`, `cpp/pm4-a740/include/pm4_a740/ib_writer.hpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `rust/metal-plan/src/batch_builder.rs`, `rust/native-metal-v2-ffi/src/lib.rs`, `NativeMetalV2FFI.h`, `.mm` | `inline_args[4]` binning SDS, `emit_render_pipeline_state_binning_{dynamic,vs_only,immutable}`, the binning compile FFI and the `.mm` producer of e82098e7 / ff59e207 (MIT, method), with A8XX registers and Turnip's `VS_BINNING` set (Mesa, MIT); their gmem begin/end changes not taken; default off |
| 0167 G28 2/3 | `cpp/air-to-nir/include/air_to_nir/{air_to_nir_cabi.h,air_to_nir.hpp}`, `cpp/air-to-nir/src/{air_to_nir_cabi,air_cache,air_to_nir,ir3_pipeline}.cpp` | `NM_AIR_FLAG_BINNING_PASS`, `want_binning`, `find_valid_output_regid` and the position driver_location of cd6ba94c (BSD-2-Clause-Patent, method); flag on bit 11; unused until 0168 |
| 0168 G28 3/3 | `.mm`, `rust/native-metal-v2-ffi/src/lib.rs`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` | the stripped binning VS producer of cd6ba94c / 093bd685 (BSD-2-Clause-Patent, method), with this project's rule for when it may replace the full VS; default off |

## WB patches 0169- (20 Dec 2026, from the AdrenoMetal fork family and onepluspad-2pro-macos)

Basis `NOTICE` items 33 and 34. All of it is methods only, from sources whose files carry SPDX `MIT`; the code is
written fresh. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0169 WB U7 | `.mm` (SPDX MIT) | the methods of AdrenoMetal f3f63b6 / 8f6a2eb / b51b7f8 (MIT): the encode thread adopts the POSIX policy and priority of the first command-buffer thread; queue priorities are counted per queue and the device gets the most urgent one; written fresh, default off (`nm-encode-sched=1`) |
| 0170 WB U8 | `.mm`, `NativeMetalV2FFI.h`, `rust/backend-xnu-adreno/src/{abi,lib,transport}.rs`, `rust/native-metal-v2-ffi/src/lib.rs` (SPDX MIT) | the methods of onepluspad-2pro-macos a372044 / aa226c1 and AdrenoMetal 6973c34 (MIT): scheduled-on-submit marks, the display hold ticket around a display-thread commit, pacing of the next held commit; our kernel's method 22 instead of the references' selector; written fresh, default off (`nm-displayhold=1`) |

## T1 patches 0171- (21 Dec 2026, from the AdrenoMetal fork family and UniXNU/NativeMetal pull requests 83, 89 and 92)

Basis `NOTICE` items 35 to 39. All of it is methods only, from sources whose files carry SPDX `MIT` (AdrenoMetal) or whose
repository licence is BSD-2-Clause-Patent (UniXNU/NativeMetal since e5173ec); the code is written fresh. No GPL code is
used. Register and descriptor words come from this project's pinned Mesa (MIT).

| Patch | Files | Basis |
|---|---|---|
| 0171 WE1 U2 | `.mm`, `tests/nmv2_objc_runtime_test.mm` (SPDX MIT) | the methods of AdrenoMetal ce5e19e / 4281728 / 3ef2bea (MIT): a refusing, already ended render encoder instead of nil, the first problem of the process in the log, a draw without a pipeline skipped and counted; written fresh, default off (`nm-refuse-enc=1`) |
| 0172 T1 R1 | `cpp/pm4-a740/src/{emitter,sysmem_3d}.cpp`, `ib_writer.hpp`, `cpp/pm4-a8xx/include/pm4_a8xx/pm4_a8xx_cabi.h`, `.mm`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp` (SPDX MIT) | the method of UniXNU/NativeMetal pull request 92 (BSD-2-Clause-Patent, `LICENSE` since e5173ec): nil colour attachments emitted as no format; written fresh, A840 only, default off (`nm-unbound-mrt=1`) |
| 0173 T1 R3a | `.mm`, `NativeMetalV2FFI.h`, `rust/metal-plan/src/batch_builder.rs`, `rust/native-metal-v2-ffi/src/lib.rs`, `tests/nmv2_objc_runtime_test.mm` (SPDX MIT / crate licence MIT) | the methods of UniXNU/NativeMetal f00ab65, 24d1597 and pull request 89 (BSD-2-Clause-Patent): commit waits for encoders open on other threads (250 ms), the FFI refuses a plan with an open pass; written fresh, default off (`nm-commit-wait=1`) |
| 0174 T1 R3b | `.mm` (SPDX MIT) | the method of UniXNU/NativeMetal 2c77683 (BSD-2-Clause-Patent): the specialisation cache keeps the first published entry; written fresh, default off (`nm-spec-keep=1`) |
| 0175 T1 R2 | `.mm`, `cpp/air-to-nir/{include/air_to_nir/bindless_safe.h,src/air_to_nir.cpp,src/air_to_nir_cabi.cpp,src/ir3_pipeline.cpp}`, `cpp/pm4-a740/{include,src}`, `cpp/pm4-a8xx/{include,src,tests}` (SPDX MIT) | the methods of UniXNU/NativeMetal dc1a084, 6790a6d and pull request 83 (a)-(c) (BSD-2-Clause-Patent): texture handle = resource id, empty texture / default sampler in the Tier-2 heaps (A6XX and A8XX words from our Mesa pin), Tier-2 slot clamp, graphics bindless bases restored across IB1 splits, no speculable preamble loads; written fresh, LRZ part (d) not taken, default off (`nm-bindless-safe=1`) |

## Patches 0176-0177 (22 Dec 2026, this project's own changes)

No third-party material: the code is this project's own, in files that carry SPDX `MIT`. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0176 | `.mm`, `cpp/pm4-a8xx/include/pm4_a8xx/descriptors_a8xx.h`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `objc/NativeAdrenoMetalV2/tests/nmv2_objc_runtime_test.mm` (SPDX MIT) | own code: UBWC for mipmapped colour textures on the A840 becomes opt-in (`nm-ubwc-mip=1` or `NM_A840_UBWC_MIP=1`, default 0); host test mode `b2t`; ObjC runtime test `test_ubwc_mip_default_linear` |
| 0177 | `tools/nm-gpubench/{nm_gpubench.mm,README.md}` (SPDX MIT) | own code: the `mipcheck` scene of NativeMetal's MIT benchmark (per-level upload and read-back of a mipmapped texture, `--mip-frames N` sampling frames, their timings valid only with the default gate) |

## Patch 0178 (22 Dec 2026, from UniXNU/NativeMetal pull request 95)

Method only, from material under BSD-2-Clause-Patent (`NOTICE` item 40); the code is written fresh in files that
carry SPDX `MIT`. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0178 | `.mm`, `objc/NativeAdrenoMetalV2/{nm_ws_capture_skip.h,tests/nm_ws_capture_skip_test.cpp}` (SPDX MIT) | the method of UniXNU/NativeMetal pull request 95, commit f99ddcd97e, first rule only (BSD-2-Clause-Patent): a capture-shaped WindowServer write on the main thread inside a frame update younger than 150 ms does not wait for the GPU, but its command buffer still waits for its submission and takes no offload path; the begin / finish hook is installed in every WindowServer process, under one lock with the ca-free-wakeup hook; written fresh, the IOSurfaceIsInUse rule not taken, built in (off: `nm-capskip=0`) |

## Patches 0179, 0183 and 0185 (22 Dec 2026, from mccding/Snapdragon8Elite-Hackintosh 17ff3d2c2b)

Method only, from material under MIT (`NOTICE` item 41); the code is written fresh in files that carry SPDX `MIT`.
No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0179 | `.mm`, `objc/NativeAdrenoMetalV2/{nm_surface_use_count.h,tests/nm_surface_use_count_test.cpp}` (SPDX MIT) | the method of mccding/Snapdragon8Elite-Hackintosh commit 17ff3d2c2b, `metal-v2/stage4-tools/patch-surface-use-count.py` (MIT), per-command-buffer part only: in WindowServer every IOSurface a command buffer reads holds one use count from -commit (or the submission) until the buffer has finished, failed or gone away, given back exactly once; written fresh, the lifetime hold and the submit wait of that file not taken, built in (off: `nm-usecount=0`) |
| 0183 | `.mm`, `objc/NativeAdrenoMetalV2/{nm_surface_use_count.h,tests/nm_surface_use_count_test.cpp}` (SPDX MIT) | this project's own follow-up to 0179 on the same method: every hold ends after 40 ms at the latest (`lowered_late`), counter `sole_holder` (others had the surface in use before the raise, nobody after the lower), surfaces made with `kIOSurfaceProhibitUseCount` never touched (`prohibited`), the raise also at -commitAndWaitUntilSubmitted, the source of the two CPU copies at the submission collected; host test with the hold limit, `sole_holder` and prohibited surfaces |
| 0185 | `.mm`, `objc/NativeAdrenoMetalV2/{nm_surface_use_count.h,tests/nm_surface_use_count_test.cpp}` (SPDX MIT) | this project's own follow-up to 0183 on the same method: the surface name is read once when WindowServer makes a texture of an IOSurface, and a CAMetalLayer drawable ("CAMetalLayer Display Drawable") is not held (`metal_skipped`), because the one GPU ring runs the app's next write after our read anyway; the raise is booked before the 40 ms timer starts; the idle-cache owner test asks `kIOSurfaceProhibitUseCount` first; comments on when WindowServer looks again and on `sole_holder`; host test: a drawable is never collected |

## Patches 0180-0182, 0184 and 0185 (22 Dec 2026, this project's own measurement tool)

No third-party code: the scene is this project's own, in a file that carries SPDX `MIT`. The measurement method (the
same blended full-screen draw into a compressed and a plain target) is that of mateusseiboth/darwin-lisa 067608d0
(MIT, `NOTICE` item 42); no text is taken. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0180 | `tools/nm-gpubench/{nm_gpubench.mm,README.md}` (SPDX MIT) | own code: nm-gpubench scene `scanoutubwc`, a 3392x2400 blended frame timed into a Private (UBWC) and a linear buffer-backed BGRA8 target, verdict `SCANOUT-UBWC worth=yes` at a ratio of at most 0.5; measurement only |
| 0181 | `tools/nm-gpubench/{nm_gpubench.mm,README.md,build.sh}` (SPDX MIT) | own code: scanoutubwc contents flat / desktop / noise, a linear IOSurface target (the buffer-backed one kept), framebuffer-fetch blending, pass path and UBWC passes from the plug-in's emitter counters, `--scanout-compare` against a `NATIVE_METAL_DISABLE_UBWC=1` run; measurement only |
| 0182 | `tools/nm-gpubench/{nm_gpubench.mm,README.md}` (SPDX MIT) | own code: scanoutubwc times an empty frame per target (the same pass, clear only, no draws) and subtracts it from each content's median before the ratios, labelled "submit to completion, minus empty frame"; measurement only |
| 0184 | `tools/nm-gpubench/{nm_gpubench.mm,README.md,scanout_verdict.h,tests/scanout_verdict_test.cpp}` (SPDX MIT) | own code: one scanoutubwc verdict rule (yes / no / not measured) for the single run and `--scanout-compare`: a verdict only when every frame used ran in system memory (run with `NATIVE_METAL_FORCE_SYSMEM=1`, value recorded), the UBWC pass counter says 1 for the compressed and 0 for the IOSurface target, the pictures agree and the two blocks of each target agree within 10 %; yes only when the fixed-function and the framebuffer-fetch ratio are both at most 0.5; the same text in every layer; the scene runs only when `--only` names it; host test `scanout_verdict_test`; measurement only |
| 0185 | `tools/nm-gpubench/{nm_gpubench.mm,README.md,scanout_verdict.h,tests/scanout_verdict_test.cpp}` (SPDX MIT) | own code: a desktop content block whose p75 minus p25 is more than 10 % of its median gives "not measured" (something else was drawing); the single run prints `SCANOUT-UBWC provisional worth=`; the verdict comment says no above 0.5; more host-test cases; measurement only |

## Patches 0186-0193 (22-23 Dec 2026, from snapdragon-hackintosh-x1 888547a and NativeMetal pull request 81)

From material under MIT (`NOTICE` item 43) and BSD-2-Clause-Patent (`NOTICE` items 37 and 44). 0186 is adapted from an MIT
patch and takes names, a few statements and parts of its tests; 0187 has a few lines in common with its source; the rest
is written fresh. All of it is in files that carry SPDX `MIT` or belong to a crate under MIT. No GPL code is used.

| Patch | Files | Basis |
|---|---|---|
| 0186 | `cpp/pm4-a740/{include/pm4_a740/ubwc_a740.h,src/{descriptors_a740,gmem_a740,sysmem_3d,ubwc_a740}.cpp}`, `cpp/pm4-a8xx/tests/a8xx_perf_rules_test.cpp`, `rust/metal-plan/src/{batch_builder,layout,lib}.rs`, `rust/native-metal-v2-ffi/src/lib.rs`, `NativeMetalV2FFI.h`, `.mm`, `tests/nmv2_objc_runtime_test.mm` (SPDX MIT / crate licence MIT) | adapted from FlintyLemming/snapdragon-hackintosh-x1 888547a, `tools/stage4-native-metal/patches/NativeMetal-x1-ds-mips.patch` (repository licence MIT): depth and stencil textures with levels, all depth levels first, then all stencil levels, one view per level, two words for the place of the stencil plane; names, a few statements and parts of the tests taken; offsets and pitches as Mesa's `fdl/fd6_layout.c` has them (MIT); built in (off: `nm-depth-mips=0`) |
| 0187 | `cpp/air-to-nir/{include/air_to_nir/air_module.hpp,src/{air_metadata,air_to_nir,air_to_nir_cabi}.cpp,src/nm_words.hpp,tests/test_air_v6_unit.cpp}`, `.mm`, `tests/nmv2_objc_runtime_test.mm` (SPDX MIT) | the methods of UniXNU/NativeMetal pull request 81, 89b22a0 and a6b8adf (BSD-2-Clause-Patent): amplification inputs, null tests of storage buffers in drawing stages, compare-and-exchange with the expected value by address, an argument encoder from a buffer binding; the lines that read the two inputs are the same as there, the rest is written fresh; built in (off: `nm-vfx=0`) |
| 0188 | `.mm`, `NativeMetalV2FFI.h`, `rust/native-metal-v2-ffi/src/lib.rs`, `tests/nmv2_objc_runtime_test.mm` (SPDX MIT / crate licence MIT) | this project's own follow-up to 0173 on the same methods (BSD-2-Clause-Patent): the commit wait is on in every program but WindowServer, an encoder counts until its endEncoding returns, a parallel encoder is waited for whoever made it (off: `nm-commit-wait=0`) |
| 0189 | `.mm`, `objc/NativeAdrenoMetalV2/{nm_xr10.h,tests/nm_xr10_test.cpp,tests/nmv2_objc_runtime_test.mm}` (SPDX MIT) | the method of FlintyLemming/snapdragon-hackintosh-x1 888547a, `tools/stage4-native-metal/photos` (MIT): a half-float window for a program that asks for wide colour, and the scale and rounding of the 10-bit codes; written fresh, built in (off: `nm-xr10-apps=0`) |
| 0190 | `tests/nmv2_objc_runtime_test.mm` (SPDX MIT) | own code: the commit-wait test ends its encoder from another queue |
| 0191 | `.mm`, `tests/nmv2_objc_runtime_test.mm` (SPDX MIT) | own code: a wide-colour window without a colour space of its own gets extended sRGB as its default |
| 0192 | `.mm` (SPDX MIT) | own code: the `nmv2-apps` state line is written once per process |
| 0193 | `.mm`, `tests/nmv2_objc_runtime_test.mm` (SPDX MIT) | own code: the driver's own staged copies of a wide-colour picture are not refused; a copy of a whole picture to or from an imported surface with 10-bit codes is |

## UniXNU/NativeMetal at f884d7ea60

- No `LICENSE` file in the repository.
- 62 `SPDX-License-Identifier: MIT` lines in 61 files (49 `MIT`, 12 `MIT */`, 1 `MIT.`), in the C/C++/ObjC sources
  and headers and in some tools.
- `Cargo.toml` `[workspace.package] license = "MIT"`; every workspace crate declares `license.workspace = true`,
  except `schema/rust`, which declares `license = "MIT"` itself. The Rust sources of those crates carry no SPDX
  line; their licence comes from their crate manifest.
- Taken: files with an SPDX MIT line, the Rust sources of the MIT crates above, and the Mesa register files below.
- Never taken: files with neither (README files, unmarked Python tools, JSON manifests, `linux-busybox/`, the
  `.ir3.bin` test assets), and `gpu-debug-harness` (0 paths in the pinned tree, 0 in the series).
- The build reads the following unmarked upstream files without this repository carrying them: `Cargo.toml` /
  `Cargo.lock` / the crate manifests (the licence declarations themselves) and `.cargo/config.toml` (a linker
  setting for `aarch64-unknown-linux-musl`, unused on macOS).

## Mesa

- Since 9 Dec 2026 (patch 0059): base is Mesa `main` at `becd7d175819317c499b75eaa742529b4fb7a092`
  (27.0-devel), tree `44ddd01ec0834991954d955b24e98d0b15fa23eb`, fetched from the mirror `pins/inputs.json`
  names (`mesa_nm`, `series_patches: 0`). This base contains the merged gen8/ir3 fixes (!46598, !47203,
  !47044, !46978; !47215 was still open at pin time and is not included), so the `nm` job applies **no**
  `patches/mesa-iceland-nm` series (the 103‑patch series below is retained in this repository, unapplied by
  this job) and then applies NativeMetal's own Mesa patches (`patches/0003-0005` in the NativeMetal tree,
  refreshed for this base in 0059; patch 0014's `safe_constlen` trim is complementary to !47044, unchanged).
  The rest of this section describes the retained pre‑0059 series and its credits.
- Before 0059: base was Mesa `staging/26.3` at `64d51cb791a6` (26.3.1), fetched from the mirror `pins/inputs.json` names
  (`mesa_nm`). Mesa's freedreno, ir3, NIR and Turnip code is MIT.
- `patches/mesa-iceland-nm/0001-0103`: 100 changes taken from Mesa's main branch and merge requests (the gen8 series
  the same hardware's Linux Mesa build carries, and newer gen8 / ir3 / Turnip fixes); each patch message names its
  Mesa author and its source (merge request and main commit). Each keeps its author's own name, address and date in
  the patch's `From:` and `Date:` lines, exactly as in the source (the Mesa main commit where there is one, otherwise
  the merge request's commit), and the addresses in its message (`Signed-off-by`, `Reviewed-by`). 92 are the source's
  change unchanged. 10 were adapted by this project and say what differs in the message, with a `Backported-by`
  line: 0014, 0022 and 0095 (3-way apply, context), 0027 and 0097-0100 (upstream CI expectation lists not taken),
  0082 (one local variable that 26.3 does not have) and 0101 (a hand-resolved conflict). Only 0103 is authored by
  this project.
  Two (0076, 0077) are the Armada distribution's freedreno A8XX patches (`NOTICE` item 3): Armada's `LICENSE.md`
  licenses modifications to bundled software under the terms of the software modified, here Mesa's MIT. One (0103)
  adds `SERIES.md`, ours.
- The job checks the result: the series' SHA-256 and, after `git am`, the Git tree
  `e4b224fa378a7fa103e9e35308462ae13344e999`. That tree is the head of this project's branch `mesa-iceland-nm`.
  (`8f28923772f1` in NativeMetal's revision strings is the commit id that branch had before the patch authors were
  restored. Between that commit and this tree only `SERIES.md` differs, a text file no build reads; the tree is what
  is checked.)
- NativeMetal patch 0014 moves NativeMetal to that Mesa. Its 22 files: the compiler revision strings and two ir3 /
  NIR API renames (5 files with an SPDX MIT line, 2 MIT-marked Python tools), `emitter.cpp` (one field rename),
  `freedreno_pm4.h` and `gen_header.py` (Mesa files with an SPDX MIT line), the Mesa register files below, and
  NativeMetal's three Mesa patches under `patches/` (Elden's, MIT: 0002 is removed because the base has it, 0003 and
  0004 are re-made for the base).

### Mesa register files (the exception: upstream NativeMetal files without an SPDX line that the series changes)

NativeMetal vendors part of Mesa's freedreno register database and the headers generated from it under
`cpp/pm4-a740/third_party/mesa-registers/`. Upstream NativeMetal's copies carry no SPDX line of their own, but they
are Mesa's: the XML files are copies of `src/freedreno/registers/adreno/*.xml` (each imports
`freedreno_copyright.xml`, the MIT text), and the headers are the output of Mesa's `gen_header.py` over them. Patch
0014 replaces their content with the same files of the Mesa tree above, so both sides of every hunk are Mesa (MIT):

- `xml/adreno/a6xx.xml`, `a6xx_gmu.xml`, `adreno_control_regs.xml`, `adreno_pm4.xml`
- `generated/a6xx.xml.h`, `a6xx-pack.xml.h`, `adreno_pm4.xml.h`, `adreno-pm4-pack.xml.h`, `adreno_control_regs.xml.h`

## UniXNU-Elden at f1609a8417

`LICENSES/SUBSYSTEM-LICENSES.md` lines 32-33:

- `gpu-metal/native-metal-a830/`: **MIT** (the A830 / gen8 delta against NativeMetal: `a8xx_*` Mesa headers,
  Mesa `85fda3b36405` patches, `air-to-nir` A830 support, `pm4-a830`).
- `gpu-metal/mesa-patches/`: **MIT**.

`drivers/adreno830/` is MIT except the files listed at line 10 as BSD-2-Clause-Patent; the series only cites A830
register facts from its MIT files (`A830Regs.h`, `Adreno830Start.cpp`) in comments.

Never taken: `gpu-metal/adreno-metal/` and `gpu-metal/adreno-metal-v2/` (their `metal2vulkan` patches are
GPL-2.0-or-later OR LGPL-3.0-or-later, line 30-31), and Elden's patch `0001-freedreno-a830-QCTDD10982019-...`
(the Mesa series carries Mesa's own change for that quirk instead, patch 0101 of `patches/mesa-iceland-nm/`).

## Files in the NativeMetal series without an SPDX line

| File | Basis |
|---|---|
| `cpp/pm4-a740/third_party/mesa-registers/generated/a8xx_descriptors.xml.h` | Elden native-metal-a830 (MIT); generated from Mesa (MIT) |
| `cpp/pm4-a740/third_party/mesa-registers/generated/a8xx_enums.xml.h` | same |
| the nine Mesa register files listed above | Mesa (MIT) |
| `patches/0002-ir3-array-to-ssa-follow-chained-removed-phis.patch` (added by 0001, removed by 0014) | Elden native-metal-a830 (MIT); a patch to Mesa (MIT) |
| `patches/0003-ir3-nir-opt-preamble-promote-load-global.patch` | same |
| `patches/0004-darwin-host-freedreno-tools-build.patch` | same |
| `rust/backend-linux-msm/src/lib.rs` | crate `backend-linux-msm`, Cargo `license` MIT |
| `rust/backend-xnu-adreno/src/chip.rs`, `lib.rs`, `transport.rs` | crate `backend-xnu-adreno`, Cargo MIT (`chip.rs` started as Elden native-metal-a830, MIT) |
| `rust/metal-plan/src/layout.rs`, `lib.rs` | crate `metal-plan`, Cargo MIT |
| `rust/metal-plan/examples/emit_*.rs` (7 files without the line; `emit_oq_batch.rs`, new, has it) | crate `metal-plan`, Cargo MIT |
| `rust/native-metal-v2-ffi/src/lib.rs` | crate `native-metal-v2-ffi`, Cargo MIT |
| `schema/rust/src/resource.rs` | crate `native-metal-schema`, Cargo `license = "MIT"` |

## ChangeWord (from ios-on-switch-lmao, in NativeMetal f884d7ea60)

- NativeMetal's `ChangeWord` (`objc/NativeAdrenoMetalV2/NativeAdrenoMetalV2.mm`, used by `RealtimeExecutor`) says it is
  adapted from `drivers/TegraGM20BMetal/word_wait.h` of brunostjohn/ios-on-switch-lmao, commit `2f29f78ff`.
- That file's first line is `// SPDX-License-Identifier: MIT` (at `2f29f78ff` and at the default branch).
- The repository's root `LICENSE` is GPL-2.0, and its `NOTICE` says the project's own code is GPL-2.0-only and that
  other files keep the licences their file headers state.
- Basis taken (owner decision, 5 Dec 2026): the file's own SPDX MIT line, the per-file statement of its author. The
  code is built from upstream NativeMetal at the pin; this repository carries none of its text. Credit: `NOTICE` item 4.
- If the author states otherwise, the bundle is rebuilt without the executors (an off switch as in the first,
  withdrawn patch 0012 of the old series) until the owner decides.

## Left out of the series (present on the source branch, not published)

| File | Why |
|---|---|
| `tools/run_objc_tests.py` | NativeMetal file with no SPDX line, not in a crate (the change was one comment). The job uses `scripts/nm-objc-tests.sh` instead. |
| `tools/verify_mesa_pin.py` | NativeMetal file with no SPDX line, not in a crate; not used by the job (the job checks the Mesa tree itself) |
| `manifests/mesa_pin.json` | same; the job's Mesa pin is `pins/inputs.json` `mesa_nm` |
| `tools/build_mesa_host.py` | Elden (MIT) but unmarked and not used by the job |
| `cpp/air-to-nir/tools/run_a830_air_tests.py` | same |
| `cpp/pm4-a830/tools/run_pm4_a830_tests.py` | same |
| `cpp/pm4-a830/README.md` | same (documentation) |
| `cpp/pm4-a740/third_party/mesa-registers/generated/a8xx_perfcntrs.xml.h` | Elden/Mesa (MIT), unmarked and included by nothing |

If upstream NativeMetal ever states a licence other than MIT, publishing stops until the owner decides.

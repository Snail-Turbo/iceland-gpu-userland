// SPDX-License-Identifier: MIT
// WindowServer IOSurface use count while the GPU reads (word nm-usecount, built in; off with nm-usecount=0 or
// NATIVE_METAL_DISABLE_USECOUNT=1).
//
// WindowServer decides by IOSurfaceIsInUse() when a picture may be drawn into again: a CPU-painted window asks before
// it draws. WindowServer gives its own count back when its next update is prepared and drops its texture when its
// command buffer is scheduled, not when the GPU has finished. So in WindowServer, every IOSurface that a command buffer
// reads holds one use count from -commit (or, for a buffer the driver submits itself, the submission) until the buffer
// has finished on the GPU, failed, or gone away unsubmitted, but never longer than kNmUseCountHoldLimitNs: WindowServer
// asks when the frame is reported done and when the next frame of that window is prepared, and looks again only when
// something on that display is updated; the display waits 50 ms for the GPU, so the hold ends after 40 ms at the
// latest.
//
// Metal windows are not held. A CAMetalLayer drawable is known by the name QuartzCore gives its surface
// (kNmUcMetalDrawableName), read once when WindowServer makes a texture of the surface; such a texture gives no surface
// to hold (nm_uc_hold_surface), and its reads are counted (metal_skipped). No name, or an error reading it: the surface
// is held like any other. Why: nobody counts a drawable (the app's Metal queue takes no count for CAMetalLayer's
// drawables, and WindowServer's texture of it takes none either), but WindowServer asks IOSurfaceIsInUse() before it
// gives a replaced drawable back to the app, so our hold could only make it skip the drawable. The app's next write to
// the drawable is GPU work, and the GPU runs every process's work on its one ring in submission order, so that write
// starts after our read has finished anyway. A late completion, on the other hand, could leave the window without a
// free drawable until something else on that display is updated: on a still screen the window would stand still. This
// relies on the one GPU ring in submission order; with a second ring or preemption it must be looked at again. An app
// that writes into its drawable with the CPU is not protected, as without the hold.
//
// Method of mccding/Snapdragon8Elite-Hackintosh commit 17ff3d2c2b, metal-v2/stage4-tools/patch-surface-use-count.py
// (MIT, per in-flight command buffer part only), written fresh for this driver's access recorder. Pure rules, shared
// by the front end and its host test.
//
// Per command buffer: surfaces are collected while it is open (each once, CFRetained; a surface created with
// kIOSurfaceProhibitUseCount is skipped, because any use-count call on it, IOSurfaceIsInUse included, aborts the
// process); the first raise call raises all of them once and starts the hold limit; the first end call (completed,
// error, device lost, dropped, or the hold limit) lowers them only if they were raised, and releases them in every case.
// Every later call does nothing, so each raise has exactly one lower.
//
// What the counters can show: sole_holder counts lowered surfaces that others (anyone, including another command
// buffer of ours) had in use before our raise and nobody had in use after our lower. It speaks only for CPU-painted
// windows, and only as the difference between two phases (with and without a window that repaints): a picture that
// WindowServer reads in every frame and nobody else counts adds to it in every phase, so read alone it proves nothing.
// seed_changed cannot show the need either: an app that asks IOSurfaceIsInUse() does not lock the picture while we
// hold it, and the seed also moves on a write lock taken without drawing.
#ifndef NM_SURFACE_USE_COUNT_H
#define NM_SURFACE_USE_COUNT_H

#include <stddef.h>
#include <stdint.h>

static constexpr uint64_t kNmUseCountLogPeriodNs = 10000000000ULL;   // the nmv2-usecount line
static constexpr uint64_t kNmUseCountHoldLimitNs = 40000000ULL;      // longest hold after the raise: 40 ms

enum NmUcState : uint8_t {
    NM_UC_OPEN = 0,     // encoding: surfaces may be collected, nothing raised
    NM_UC_RAISED = 1,   // committed / submitted: the collected surfaces hold one use count each
    NM_UC_DONE = 2,     // ended: counts given back (if raised), references released; nothing more happens
};

enum NmUcEnd : uint8_t {
    NM_UC_END_COMPLETED = 0,     // the GPU finished it
    NM_UC_END_ERROR = 1,         // it failed (submission or GPU error), fence retired
    NM_UC_END_UNRETIRED = 2,     // it failed and the fence was not seen to retire (timeout, device lost)
    NM_UC_END_DROPPED = 3,       // the command buffer went away (never committed, or no completion came)
    NM_UC_END_LATE = 4,          // the hold limit ran out before any other end
};

// One surface held by a command buffer. `surface` is an opaque CFRetained IOSurfaceRef in the driver.
struct NmUcEntry {
    const void *surface;
    uint32_t seed_at_raise;
    bool others_at_raise;        // IOSurfaceIsInUse() said yes just before our raise
};

// The name QuartzCore gives the surface of a CAMetalLayer drawable.
static constexpr char kNmUcMetalDrawableName[] = "CAMetalLayer Display Drawable";

// true only for exactly that name; no name (nullptr) or any other name is not a drawable.
static inline bool nm_uc_name_is_metal_drawable(const char *name) {
    if (!name) return false;
    for (size_t i = 0;; ++i) {
        if (name[i] != kNmUcMetalDrawableName[i]) return false;
        if (name[i] == '\0') return true;
    }
}

// The surface a texture read holds: none for a texture of a CAMetalLayer drawable (flag read when it was made).
static inline const void *nm_uc_hold_surface(const void *surface, bool metal_drawable) {
    return metal_drawable ? nullptr : surface;
}

// A surface read may be added only while the command buffer is open.
static inline bool nm_uc_may_collect(NmUcState s) { return s == NM_UC_OPEN; }

enum NmUcCollect : uint8_t {
    NM_UC_COLLECT_ADD = 0,         // new for this buffer: retain and keep it
    NM_UC_COLLECT_HAVE = 1,        // already kept by this buffer
    NM_UC_COLLECT_PROHIBITED = 2,  // made with kIOSurfaceProhibitUseCount: never touch its count (counted)
    NM_UC_COLLECT_CLOSED = 3,      // the buffer is no longer open
};

// What to do with a surface read. `prohibited` is asked only for a surface this buffer does not have yet.
static inline NmUcCollect nm_uc_collect_decide(NmUcState s, bool already, bool prohibited) {
    if (!nm_uc_may_collect(s)) return NM_UC_COLLECT_CLOSED;
    if (already) return NM_UC_COLLECT_HAVE;
    if (prohibited) return NM_UC_COLLECT_PROHIBITED;
    return NM_UC_COLLECT_ADD;
}

// -commit or the submission: true exactly once (raise the collected surfaces now and start the hold limit), false on
// every later call and after the end.
static inline bool nm_uc_raise_step(NmUcState *s) {
    if (*s != NM_UC_OPEN) return false;
    *s = NM_UC_RAISED;
    return true;
}

// Any way out: true when the surfaces were raised and must be lowered now; the state is DONE afterwards, so a second
// end (completion after the hold limit, completion and then dealloc, or two completion calls) lowers nothing.
static inline bool nm_uc_end_step(NmUcState *s) {
    const bool lower = (*s == NM_UC_RAISED);
    *s = NM_UC_DONE;
    return lower;
}

// After our lower: everybody else had let go while the GPU was still reading.
static inline bool nm_uc_sole_holder(bool others_at_raise, bool in_use_after_lower) {
    return others_at_raise && !in_use_after_lower;
}

// Process-wide balance (WindowServer), for the counter line.
struct NmUcBalance {
    uint64_t raised = 0;           // use counts raised
    uint64_t lowered = 0;          // use counts given back
    uint64_t held = 0;             // held now (raised - lowered)
    uint64_t held_max = 0;         // most held at once
    uint64_t sole_holder = 0;      // lowered surfaces that nobody else held any more (the hold was needed)
    uint64_t lowered_late = 0;     // lowered by the hold limit before the command buffer ended
    uint64_t seed_changed = 0;     // lowered surfaces whose seed moved between raise and lower (not evidence)
    uint64_t lowered_error = 0;    // lowered after a failed command buffer (fence retired)
    uint64_t lowered_unretired = 0;  // lowered without a retired fence (timeout, device lost)
    uint64_t lowered_dropped = 0;  // lowered because the command buffer went away without completing
    uint64_t released_unraised = 0;  // surfaces collected but never raised (never committed), released only
    uint64_t prohibited = 0;       // surface reads skipped: made with kIOSurfaceProhibitUseCount
    uint64_t metal_skipped = 0;    // texture reads not held: a CAMetalLayer drawable
    uint64_t underflow = 0;        // a lower with nothing held: must stay 0
};

static inline void nm_uc_note_raise(NmUcBalance *b, uint64_t n) {
    b->raised += n;
    b->held += n;
    if (b->held > b->held_max) b->held_max = b->held;
}

static inline void nm_uc_note_lower(NmUcBalance *b, uint64_t n, uint64_t seed_changed, uint64_t sole_holder,
                                    NmUcEnd how) {
    const uint64_t take = n <= b->held ? n : b->held;
    b->underflow += n - take;
    b->held -= take;
    b->lowered += n;
    b->seed_changed += seed_changed;
    b->sole_holder += sole_holder;
    if (how == NM_UC_END_ERROR) b->lowered_error += n;
    else if (how == NM_UC_END_UNRETIRED) b->lowered_unretired += n;
    else if (how == NM_UC_END_DROPPED) b->lowered_dropped += n;
    else if (how == NM_UC_END_LATE) b->lowered_late += n;
}

static inline void nm_uc_note_release_unraised(NmUcBalance *b, uint64_t n) { b->released_unraised += n; }

static inline void nm_uc_note_prohibited(NmUcBalance *b, uint64_t n) { b->prohibited += n; }

static inline void nm_uc_note_metal_skipped(NmUcBalance *b, uint64_t n) { b->metal_skipped += n; }

// true: the hold limit of a buffer raised at raise_ns has run out at now_ns.
static inline bool nm_uc_hold_expired(uint64_t raise_ns, uint64_t now_ns) {
    return now_ns >= raise_ns && now_ns - raise_ns >= kNmUseCountHoldLimitNs;
}

// true: a counter line is due (the first call, or a full period after the last line).
static inline bool nm_uc_log_due(uint64_t last_ns, uint64_t now_ns) {
    return last_ns == 0ULL || (now_ns >= last_ns && now_ns - last_ns >= kNmUseCountLogPeriodNs);
}

#endif  // NM_SURFACE_USE_COUNT_H

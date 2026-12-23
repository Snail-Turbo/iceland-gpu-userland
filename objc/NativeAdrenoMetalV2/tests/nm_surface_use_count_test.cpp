// SPDX-License-Identifier: MIT
// Host test of the WindowServer surface use-count rules (nm_surface_use_count.h). A model of the driver's command
// buffers uses the header exactly as the front end does (collect while open, skipping surfaces made with
// kIOSurfaceProhibitUseCount and textures of CAMetalLayer drawables; raise at -commit and again at the submission, only
// when something was collected; a 40 ms hold limit started by the raise; end on completion / error / unretired fence /
// device lost / drop / dealloc / hold limit), over many seeded random interleavings on a clock. Every surface's use
// count must end at 0, never go below 0, no command buffer may lower twice, no hold may outlive the limit, a prohibited
// surface's count is never touched, a CAMetalLayer drawable is never collected (never retained, its count never asked
// or changed by us), and sole_holder may count a surface only when our buffer really was its last holder.
#include <cstdint>
#include <cstdio>
#include <vector>

#include "../nm_surface_use_count.h"

namespace {
int g_fail = 0;
int g_checks = 0;
void check(bool ok, const char *what) {
    ++g_checks;
    if (!ok) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        ++g_fail;
    }
}

struct Rng {
    uint64_t s;
    uint64_t next() {
        uint64_t z = (s += 0x9e3779b97f4a7c15ULL);
        z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
        z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
        return z ^ (z >> 31);
    }
    uint32_t below(uint32_t n) { return (uint32_t)(next() % n); }
};

constexpr uint64_t kMs = 1000000ULL;

struct Surface {
    int64_t use = 0;       // IOSurface use count (ours + others)
    int64_t ws = 0;        // WindowServer's own holds (the "others")
    int64_t refs = 1;      // CFRetain count (1: the owner)
    uint32_t seed = 0;     // IOSurface seed
    bool prohibited = false;   // made with kIOSurfaceProhibitUseCount
    bool aborted = false;      // a use-count call reached a prohibited surface (the process would abort)
    bool metal_drawable = false;   // its texture is flagged as a CAMetalLayer drawable
    bool metal_touched = false;    // we asked or changed the count of a drawable, or retained it
    bool went_negative = false;
};

struct Cb {
    NmUcState st = NM_UC_OPEN;
    std::vector<NmUcEntry> e;
    std::vector<bool> alone;   // per entry: at some moment of the hold, this buffer was the surface's only holder
    int lowers = 0;            // end calls that lowered
    bool committed = false;
    bool completed = false;    // its completion has run
    bool raised_once = false;  // something was raised (so exactly one lower is owed)
    bool timer_pending = false;
    bool late = false;         // the hold limit ended it
    uint64_t raise_ns = 0;
};

struct Model {
    std::vector<Surface> surf;
    NmUcBalance bal;
    uint64_t now = 1;
    uint64_t double_lower = 0, sole_without_truth = 0, late_surfaces = 0, late_wins = 0, timer_noops = 0;

    explicit Model(size_t n) : surf(n) {}
    bool in_use(Surface &s) {   // IOSurfaceIsInUse
        if (s.prohibited) s.aborted = true;
        if (s.metal_drawable) s.metal_touched = true;
        return s.use > 0;
    }
    // -[NMV2CommandBuffer _recordCommandAccesses:] (or a CPU copy at submission) with a read of an IOSurface
    void collect(Cb &cb, size_t i) {
        // nm_v2_texture_use_surface: a texture of a CAMetalLayer drawable gives no surface
        if (!nm_uc_hold_surface(&surf[i], surf[i].metal_drawable)) {
            nm_uc_note_metal_skipped(&bal, 1);
            return;
        }
        bool have = false;
        for (const NmUcEntry &x : cb.e)
            if (x.surface == &surf[i]) have = true;
        const NmUcCollect c = nm_uc_collect_decide(cb.st, have, !have && surf[i].prohibited);
        if (c == NM_UC_COLLECT_PROHIBITED) nm_uc_note_prohibited(&bal, 1);
        if (c != NM_UC_COLLECT_ADD) return;
        surf[i].refs++;   // CFRetain
        if (surf[i].metal_drawable) surf[i].metal_touched = true;
        cb.e.push_back(NmUcEntry{&surf[i], 0u, false});
        cb.alone.push_back(false);
    }
    // -commit, -commitAndWaitUntilSubmitted and -_executeCommitOnSubmitQueue
    void raise(Cb &cb) {
        if (cb.e.empty() || !nm_uc_raise_step(&cb.st)) return;
        for (NmUcEntry &x : cb.e) {
            Surface *s = (Surface *)x.surface;
            x.others_at_raise = in_use(*s);
            if (s->prohibited) s->aborted = true;
            if (s->metal_drawable) s->metal_touched = true;
            s->use++;   // IOSurfaceIncrementUseCount
            x.seed_at_raise = s->seed;
        }
        nm_uc_note_raise(&bal, cb.e.size());
        cb.raised_once = true;
        cb.timer_pending = true;   // dispatch_after(40 ms)
        cb.raise_ns = now;
        note_alone(cb);
    }
    void note_alone(Cb &cb) {
        if (cb.st != NM_UC_RAISED) return;
        for (size_t k = 0; k < cb.e.size(); ++k)
            if (((Surface *)cb.e[k].surface)->use == 1) cb.alone[k] = true;
    }
    // completion, failure, dealloc, hold limit
    void end(Cb &cb, NmUcEnd how) {
        const bool lower = nm_uc_end_step(&cb.st);
        std::vector<NmUcEntry> snap;
        std::vector<bool> alone;
        snap.swap(cb.e);
        alone.swap(cb.alone);
        uint64_t changed = 0, sole = 0;
        for (size_t k = 0; k < snap.size(); ++k) {
            Surface *s = (Surface *)snap[k].surface;
            if (lower) {
                if (s->use == 1) alone[k] = true;
                if (s->seed != snap[k].seed_at_raise) changed++;
                if (s->prohibited) s->aborted = true;
                if (s->metal_drawable) s->metal_touched = true;
                s->use--;   // IOSurfaceDecrementUseCount
                if (s->use < 0) s->went_negative = true;
                if (nm_uc_sole_holder(snap[k].others_at_raise, in_use(*s))) {
                    sole++;
                    if (!alone[k]) sole_without_truth++;
                }
            }
            s->refs--;   // CFRelease
        }
        if (lower) {
            cb.lowers++;
            if (cb.lowers > 1) double_lower++;
            if (how == NM_UC_END_LATE) { late_wins++; late_surfaces += snap.size(); }
            if (!snap.empty()) nm_uc_note_lower(&bal, snap.size(), changed, sole, how);
        } else if (!snap.empty()) {
            nm_uc_note_release_unraised(&bal, snap.size());
        }
    }
    // The 40 ms timer of one buffer fires (it holds the buffer weakly: a freed buffer has no timer any more).
    void fire_timer(Cb &cb) {
        if (!cb.timer_pending || !nm_uc_hold_expired(cb.raise_ns, now)) return;
        cb.timer_pending = false;
        if (cb.st != NM_UC_RAISED) timer_noops++;
        else cb.late = true;
        end(cb, NM_UC_END_LATE);
    }
    // An app that draws only when IOSurfaceIsInUse() says no.
    void app_draw(size_t i) {
        if (surf[i].use == 0) surf[i].seed++;
    }
    void ws_take(size_t i) { surf[i].use++; surf[i].ws++; }
    void ws_give(size_t i) {
        if (surf[i].ws > 0) { surf[i].use--; surf[i].ws--; }
    }
};

struct Totals {
    uint64_t rounds = 0, steps = 0, cbs = 0, raised = 0, completed = 0, failed = 0, unretired = 0, lost = 0,
             dropped_open = 0, dropped_raised = 0, dealloc_after_end = 0, held_max = 0, done_before_limit = 0,
             done_at_limit = 0, done_after_limit = 0, late = 0, sole = 0, prohibited = 0, metal_skipped = 0,
             timer_noops = 0;
};

void run_round(uint64_t seed, Totals &t) {
    Rng r{seed};
    Model m(12);
    m.surf[11].prohibited = true;   // one surface made with kIOSurfaceProhibitUseCount
    m.surf[10].metal_drawable = true;   // one CAMetalLayer drawable (WindowServer's own take and give still reach it)
    std::vector<Cb> live;
    const int steps = 4000;
    auto complete = [&](Cb &cb) {
        const uint32_t how = r.below(10);
        const NmUcEnd e = how < 7 ? NM_UC_END_COMPLETED : (how < 9 ? NM_UC_END_ERROR : NM_UC_END_UNRETIRED);
        if (cb.st == NM_UC_RAISED) t.done_before_limit++;
        else if (cb.late) t.done_after_limit++;   // the limit came first
        m.end(cb, e);
        cb.completed = true;
        if (e == NM_UC_END_COMPLETED) t.completed++; else if (e == NM_UC_END_ERROR) t.failed++; else t.unretired++;
        if (r.below(4) == 0) m.end(cb, e);   // a second completion call
    };
    auto retire = [&](size_t i) {   // the buffer is freed: dealloc ends what is left; its weak timer is gone
        Cb &cb = live[i];
        if (cb.st == NM_UC_RAISED) t.dropped_raised++;
        else if (cb.st == NM_UC_OPEN) t.dropped_open++;
        else t.dealloc_after_end++;
        m.end(cb, NM_UC_END_DROPPED);
        check(!cb.raised_once || cb.lowers == 1, "a raised buffer is lowered exactly once");
        live.erase(live.begin() + (long)i);
    };
    for (int k = 0; k < steps; ++k) {
        // the clock: 0 to 3 ms per step, so completions fall before, at and after the 40 ms limit
        m.now += (uint64_t)r.below(4) * kMs + r.below(1000);
        // expired hold limits; a completion due at the same moment wins half of the time
        for (Cb &cb : live) {
            if (!cb.timer_pending || !nm_uc_hold_expired(cb.raise_ns, m.now)) continue;
            if (cb.committed && !cb.completed && cb.st == NM_UC_RAISED && r.below(2)) {
                t.done_at_limit++;
                complete(cb);
                t.done_before_limit--;   // counted as "at the limit" instead
            }
            m.fire_timer(cb);
        }
        for (const Cb &cb : live)
            if (cb.st == NM_UC_RAISED && nm_uc_hold_expired(cb.raise_ns, m.now)) {
                check(false, "no hold outlives the 40 ms limit");
                return;
            }
        const uint32_t op = r.below(100);
        if (op < 12 && live.size() < 24) {
            live.emplace_back();
            t.cbs++;
        } else if (live.empty()) {
            continue;
        } else if (op < 36) {   // a read recorded (or the source of a CPU copy at submission)
            Cb &cb = live[r.below((uint32_t)live.size())];
            m.collect(cb, r.below((uint32_t)m.surf.size()));
        } else if (op < 46) {   // -commit / commitAndWaitUntilSubmitted, sometimes followed by the submit path's raise
            Cb &cb = live[r.below((uint32_t)live.size())];
            if (cb.committed) continue;
            const bool first = cb.st == NM_UC_OPEN && !cb.e.empty();
            cb.committed = true;
            m.raise(cb);
            if (r.below(2)) m.raise(cb);
            if (first && cb.st == NM_UC_RAISED) t.raised++;
        } else if (op < 62) {   // completion of a committed buffer: done, error, or no retired fence; then freed
            const size_t i = r.below((uint32_t)live.size());
            Cb &cb = live[i];
            if (!cb.committed || cb.completed) continue;
            complete(cb);
            if (r.below(3)) {
                retire(i);   // dealloc after the end
            }
        } else if (op < 66) {   // freed: never committed, committed with no completion, or after its completion
            retire(r.below((uint32_t)live.size()));
        } else if (op < 67) {   // device lost: every committed buffer fails with no retired fence
            for (Cb &cb : live)
                if (cb.st == NM_UC_RAISED) { m.end(cb, NM_UC_END_UNRETIRED); cb.completed = true; t.lost++; }
        } else if (op < 76) {   // WindowServer takes its own count of a picture
            m.ws_take(r.below(11));
        } else if (op < 88) {   // WindowServer gives its own count back
            m.ws_give(r.below(11));
        } else {                // apps draw into free buffers
            m.app_draw(r.below((uint32_t)m.surf.size()));
        }
        for (Cb &cb : live) m.note_alone(cb);
        for (const Surface &s : m.surf)
            if (s.use < 0 || s.went_negative || s.aborted) { check(false, "use count below 0, or prohibited touched"); return; }
        if (m.surf[10].metal_touched || m.surf[10].refs != 1 || m.surf[10].use != m.surf[10].ws) {
            check(false, "a CAMetalLayer drawable is never collected");
            return;
        }
    }
    // Teardown: every buffer still alive ends one way or another; WindowServer gives its counts back.
    while (!live.empty()) {
        if (live.back().committed && !live.back().completed && r.below(2)) complete(live.back());
        retire(live.size() - 1);
    }
    for (size_t i = 0; i < m.surf.size(); ++i)
        while (m.surf[i].ws > 0) m.ws_give(i);
    bool zero = true, refs = true, untouched = true, drawable = true;
    for (const Surface &s : m.surf) {
        zero = zero && s.use == 0 && !s.went_negative;
        refs = refs && s.refs == 1;
        untouched = untouched && !s.aborted;
        drawable = drawable && !s.metal_touched;
    }
    check(drawable, "a CAMetalLayer drawable is never collected, retained, asked or counted by us");
    check(zero, "every surface's use count ends at 0 and never went below 0");
    check(refs, "every CFRetain has its CFRelease");
    check(untouched, "no use-count call on a prohibited surface");
    check(m.double_lower == 0, "no command buffer lowers twice");
    check(m.bal.held == 0 && m.bal.underflow == 0 && m.bal.raised == m.bal.lowered, "balance: held 0, no underflow");
    check(m.bal.lowered_late == m.late_surfaces, "lowered_late counts exactly the holds the limit ended");
    check(m.sole_without_truth == 0, "sole_holder only when our buffer was the surface's last holder");
    check(m.bal.sole_holder <= m.bal.lowered, "sole_holder within the lowered surfaces");
    check(m.bal.seed_changed == 0, "an app that honours IOSurfaceIsInUse never changes a surface while it is held");
    if (m.bal.held_max > t.held_max) t.held_max = m.bal.held_max;
    t.late += m.late_wins;
    t.sole += m.bal.sole_holder;
    t.prohibited += m.bal.prohibited;
    t.metal_skipped += m.bal.metal_skipped;
    t.timer_noops += m.timer_noops;
    t.rounds++;
    t.steps += steps;
}
}  // namespace

int main() {
    // The state machine alone.
    {
        NmUcState s = NM_UC_OPEN;
        check(nm_uc_may_collect(s), "open: collect");
        check(nm_uc_raise_step(&s) && s == NM_UC_RAISED, "first raise raises");
        check(!nm_uc_may_collect(s), "raised: no more collecting");
        check(!nm_uc_raise_step(&s), "second raise does nothing");
        check(nm_uc_end_step(&s) && s == NM_UC_DONE, "end after raise lowers");
        check(!nm_uc_end_step(&s), "second end lowers nothing");
        check(!nm_uc_raise_step(&s), "raise after the end does nothing");
        NmUcState o = NM_UC_OPEN;
        check(!nm_uc_end_step(&o) && o == NM_UC_DONE, "end of a never-committed buffer lowers nothing");
        check(!nm_uc_may_collect(o), "ended: no more collecting");
        check(nm_uc_collect_decide(NM_UC_OPEN, false, false) == NM_UC_COLLECT_ADD &&
                  nm_uc_collect_decide(NM_UC_OPEN, true, false) == NM_UC_COLLECT_HAVE &&
                  nm_uc_collect_decide(NM_UC_OPEN, false, true) == NM_UC_COLLECT_PROHIBITED &&
                  nm_uc_collect_decide(NM_UC_RAISED, false, false) == NM_UC_COLLECT_CLOSED &&
                  nm_uc_collect_decide(NM_UC_DONE, false, true) == NM_UC_COLLECT_CLOSED,
              "collect: add, have, prohibited, closed");
        check(kNmUseCountHoldLimitNs == 40 * kMs, "the hold limit is 40 ms (below the display's 50 ms wait)");
        check(nm_uc_sole_holder(true, false) && !nm_uc_sole_holder(true, true) && !nm_uc_sole_holder(false, false) &&
                  !nm_uc_sole_holder(false, true),
              "sole holder: others before the raise, nobody after the lower");
        check(!nm_uc_hold_expired(1000, 1000 + kNmUseCountHoldLimitNs - 1) &&
                  nm_uc_hold_expired(1000, 1000 + kNmUseCountHoldLimitNs) && !nm_uc_hold_expired(1000, 999),
              "hold limit at 40 ms");
    }
    // The balance and the seed counter.
    {
        Model m(2);
        Cb a, b;
        m.collect(a, 0);
        m.collect(a, 0);   // the same surface twice: once
        m.collect(a, 1);
        check(a.e.size() == 2, "a surface is collected once per command buffer");
        m.raise(a);
        m.collect(b, 0);
        m.raise(b);
        check(m.surf[0].use == 2 && m.surf[1].use == 1, "two buffers reading one surface hold it twice");
        check(m.bal.held == 3 && m.bal.held_max == 3, "held and held_max");
        m.app_draw(0);
        check(m.surf[0].seed == 0, "a well-behaved app does not draw into a surface in use");
        m.surf[1].seed++;   // a writer that ignores the count
        m.end(a, NM_UC_END_COMPLETED);
        check(m.bal.seed_changed == 1, "seed changed while held: counted");
        m.end(b, NM_UC_END_ERROR);
        check(m.bal.lowered_error == 1 && m.bal.held == 0 && m.surf[0].use == 0, "error path lowers");
        NmUcBalance u;
        nm_uc_note_lower(&u, 1, 0, 0, NM_UC_END_COMPLETED);
        check(u.underflow == 1 && u.held == 0, "a lower with nothing held is an underflow, held stays 0");
        check(nm_uc_log_due(0, 5) && !nm_uc_log_due(1000, 1000 + kNmUseCountLogPeriodNs - 1) &&
                  nm_uc_log_due(1000, 1000 + kNmUseCountLogPeriodNs),
              "10 s counter line cadence");
        Cb e;
        m.raise(e);
        check(e.st == NM_UC_OPEN && !e.timer_pending && m.bal.raised == 3,
              "nothing collected: nothing raised, no timer, the buffer stays open");
    }
    // The 40 ms hold limit: before, at, and after it.
    {
        Model m(1);
        Cb a;
        m.collect(a, 0);
        m.raise(a);
        m.now += kNmUseCountHoldLimitNs - 1;
        m.fire_timer(a);
        check(a.st == NM_UC_RAISED && m.surf[0].use == 1, "39.9 ms: still held");
        m.now += 1;
        m.fire_timer(a);
        check(a.st == NM_UC_DONE && m.surf[0].use == 0 && m.bal.lowered_late == 1 && a.lowers == 1,
              "40 ms: the limit lowers, counted as lowered_late");
        m.end(a, NM_UC_END_COMPLETED);   // the completion comes later
        check(a.lowers == 1 && m.bal.lowered == 1 && m.bal.lowered_late == 1 && m.surf[0].use == 0 &&
                  m.surf[0].refs == 1,
              "a completion after the limit lowers nothing more");
        Cb b;
        m.collect(b, 0);
        m.raise(b);
        m.now += 10 * kMs;
        m.end(b, NM_UC_END_COMPLETED);
        m.now += kNmUseCountHoldLimitNs;
        m.fire_timer(b);
        check(b.lowers == 1 && m.bal.lowered_late == 1 && m.bal.lowered == 2 && m.timer_noops == 1,
              "a timer after the completion does nothing");
    }
    // sole_holder.
    {
        Model m(1);
        Cb a, b, c;
        m.ws_take(0);
        m.collect(a, 0);
        m.raise(a);
        m.ws_give(0);   // WindowServer lets go while the GPU still reads
        m.end(a, NM_UC_END_COMPLETED);
        check(m.bal.sole_holder == 1, "others let go during the read: sole_holder");
        m.ws_take(0);
        m.collect(b, 0);
        m.raise(b);
        m.end(b, NM_UC_END_COMPLETED);
        check(m.bal.sole_holder == 1, "others still hold it after the lower: not counted");
        m.ws_give(0);
        m.collect(c, 0);
        m.raise(c);
        m.end(c, NM_UC_END_COMPLETED);
        check(m.bal.sole_holder == 1 && m.sole_without_truth == 0, "nobody held it before the raise: not counted");
    }
    // A surface made with kIOSurfaceProhibitUseCount.
    {
        Model m(2);
        m.surf[0].prohibited = true;
        Cb a;
        m.collect(a, 0);
        m.collect(a, 0);
        m.collect(a, 1);
        check(a.e.size() == 1 && m.bal.prohibited == 2, "a prohibited surface is skipped and counted");
        m.raise(a);
        m.end(a, NM_UC_END_COMPLETED);
        check(!m.surf[0].aborted && m.surf[0].use == 0 && m.surf[0].refs == 1 && m.surf[1].use == 0,
              "its count is never touched, the other surface is held and given back");
        Cb b;
        m.collect(b, 0);
        m.raise(b);
        check(b.st == NM_UC_OPEN && m.bal.raised == 1 && !m.surf[0].aborted,
              "a buffer that only read a prohibited surface raises nothing");
    }
    // A CAMetalLayer drawable: known by its surface name only, never collected.
    {
        check(nm_uc_name_is_metal_drawable(kNmUcMetalDrawableName) &&
                  nm_uc_name_is_metal_drawable("CAMetalLayer Display Drawable") &&
                  !nm_uc_name_is_metal_drawable(nullptr) && !nm_uc_name_is_metal_drawable("") &&
                  !nm_uc_name_is_metal_drawable("CAMetalLayer Display") &&
                  !nm_uc_name_is_metal_drawable("CAMetalLayer Display Drawable ") &&
                  !nm_uc_name_is_metal_drawable("cametallayer display drawable") &&
                  !nm_uc_name_is_metal_drawable("IOSurface"),
              "only the exact drawable name marks a drawable; no name is held as before");
        int x = 0;
        check(nm_uc_hold_surface(&x, false) == &x && nm_uc_hold_surface(&x, true) == nullptr,
              "a flagged texture gives no surface to hold");
        Model m(2);
        m.surf[0].metal_drawable = true;
        Cb a;
        m.collect(a, 0);
        m.collect(a, 0);
        m.collect(a, 1);
        check(a.e.size() == 1 && m.bal.metal_skipped == 2 && m.bal.prohibited == 0,
              "a drawable is never collected, each read counted as metal_skipped");
        m.raise(a);
        m.now += kNmUseCountHoldLimitNs;
        m.fire_timer(a);
        m.end(a, NM_UC_END_COMPLETED);
        check(!m.surf[0].metal_touched && m.surf[0].use == 0 && m.surf[0].refs == 1 && m.surf[1].use == 0 &&
                  m.surf[1].refs == 1 && m.bal.raised == 1 && m.bal.lowered == 1,
              "the drawable's count and references are never touched, the other surface is held and given back");
        Cb b;
        m.collect(b, 0);
        m.raise(b);
        m.end(b, NM_UC_END_DROPPED);
        check(b.st == NM_UC_DONE && m.bal.raised == 1 && m.bal.released_unraised == 0 && !m.surf[0].metal_touched,
              "a buffer that only read a drawable raises nothing and holds nothing");
    }
    // Seeded random interleavings.
    Totals t;
    for (uint64_t seed = 1; seed <= 300; ++seed) run_round(seed * 0x2545f4914f6cdd1dULL, t);
    check(t.completed > 0 && t.failed > 0 && t.unretired > 0 && t.lost > 0 && t.dropped_open > 0 &&
              t.dropped_raised > 0 && t.done_before_limit > 0 && t.done_at_limit > 0 && t.done_after_limit > 0 &&
              t.late > 0 && t.sole > 0 && t.prohibited > 0 && t.metal_skipped > 0 && t.timer_noops > 0,
          "every way out was exercised");
    if (g_fail) {
        std::fprintf(stderr, "FAIL: %d of %d check(s)\n", g_fail, g_checks);
        return 1;
    }
    std::printf("PASS: WindowServer surface use count: %d checks; %llu seeded rounds, %llu steps, %llu command buffers "
                "(%llu raised; ends: %llu completed, %llu failed, %llu unretired, %llu device lost, %llu dropped open, "
                "%llu dropped raised, %llu dealloc after the end); completions %llu before the 40 ms limit, %llu at it, "
                "%llu after it; %llu ended by the limit (lowered_late), %llu timers after the end did nothing; "
                "sole_holder %llu; %llu prohibited reads skipped; %llu CAMetalLayer drawable reads not held; every use "
                "count back at 0, never below 0, no double lower, no hold past 40 ms, most held at once %llu\n",
                g_checks, (unsigned long long)t.rounds, (unsigned long long)t.steps, (unsigned long long)t.cbs,
                (unsigned long long)t.raised, (unsigned long long)t.completed, (unsigned long long)t.failed,
                (unsigned long long)t.unretired, (unsigned long long)t.lost, (unsigned long long)t.dropped_open,
                (unsigned long long)t.dropped_raised, (unsigned long long)t.dealloc_after_end,
                (unsigned long long)t.done_before_limit, (unsigned long long)t.done_at_limit,
                (unsigned long long)t.done_after_limit, (unsigned long long)t.late, (unsigned long long)t.timer_noops,
                (unsigned long long)t.sole, (unsigned long long)t.prohibited, (unsigned long long)t.metal_skipped,
                (unsigned long long)t.held_max);
    return 0;
}

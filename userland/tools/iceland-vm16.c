/*
 * iceland-vm16: are the kernel's placements for this process on 16 KiB?
 *
 * The iceland kernel has 4 KiB pages under an arm64 macOS user space built for 16 KiB. Since M16 (kernel branch m16-1,
 * word icevm16, built in =1) every non-fixed placement in a 64-bit user map and the executable's and dyld's slides are
 * on 16 KiB. This program asks for N placements of each kind, checks address % 16384 == 0 and prints the slides.
 *
 *   iceland-vm16 [-n N] [-q] [image ...]
 *     -n N     placements per class (default 64, 1..4096)
 *     -q       only the summary lines
 *     image    more images to dlopen (default: three PAM modules, which are on disk, not in the shared cache)
 *
 * Every line starts "icevm16t:". The last is "icevm16t: RESULT PASS|FAIL checked=<n> bad=<n> skipped=<classes>";
 * exit 0 on PASS, 1 on FAIL, 2 on a usage error. Odd 4 KiB allocations are made and kept between the others on
 * purpose: they leave 4 KiB-granular holes, so a kernel that only rounds to its own page shows up at once
 * (icevm16=0: mach_vm_* and MAP_JIT classes FAIL, mmap passes).
 *
 * No private API beyond _dyld_get_shared_cache_range (libdyld's export, declared here). Nothing is written anywhere.
 */
#include <dlfcn.h>
#include <errno.h>
#include <mach-o/dyld.h>
#include <mach-o/dyld_images.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define K16      ((uint64_t)16384)
#define K4       ((uint64_t)4096)
#define MAXN     4096

extern const void *_dyld_get_shared_cache_range(size_t *length);

static int quiet;
static unsigned long total_checked, total_bad;
static char skipped[256];

static void
skip(const char *cls, const char *why)
{
	printf("icevm16t: %-14s skipped: %s\n", cls, why);
	if (strlen(skipped) + strlen(cls) + 2 < sizeof(skipped)) {
		if (skipped[0]) {
			strcat(skipped, ",");
		}
		strcat(skipped, cls);
	}
}

static void
report(const char *cls, unsigned n, unsigned bad, uint64_t first_bad, uint64_t lo, uint64_t hi)
{
	total_checked += n;
	total_bad += bad;
	printf("icevm16t: %-14s n=%u bad=%u", cls, n, bad);
	if (bad) {
		printf(" first_bad=0x%llx", (unsigned long long)first_bad);
	}
	if (n) {
		printf(" range=0x%llx..0x%llx", (unsigned long long)lo, (unsigned long long)hi);
	}
	printf("\n");
}

struct tally {
	unsigned n, bad;
	uint64_t first_bad, lo, hi;
};

static void
tally(struct tally *t, const char *cls, uint64_t a)
{
	if (t->n == 0 || a < t->lo) {
		t->lo = a;
	}
	if (a > t->hi) {
		t->hi = a;
	}
	t->n++;
	if (a % K16) {
		if (t->bad++ == 0) {
			t->first_bad = a;
		}
		if (!quiet) {
			printf("icevm16t:   %s 0x%llx is not on 16 KiB (+0x%llx)\n", cls,
			    (unsigned long long)a, (unsigned long long)(a % K16));
		}
	}
}

/* an odd 4 KiB allocation that stays: the hole after it is 12 KiB */
static void
wedge(void)
{
	mach_vm_address_t a = 0;
	(void)mach_vm_allocate(mach_task_self(), &a, K4, VM_FLAGS_ANYWHERE);
}

static uint64_t
size_for(unsigned i)
{
	static const uint64_t s[] = { K4, K16, 3 * K4, 5 * K16, K4 * 7, 64 * K16, K16 + K4, 256 * K16 };
	return s[i % (sizeof(s) / sizeof(s[0]))];
}

static void *
thread_main(void *arg)
{
	*(uint64_t *)arg = (uint64_t)(uintptr_t)pthread_get_stackaddr_np(pthread_self());
	return NULL;
}

int
main(int argc, char **argv)
{
	unsigned n = 64, i;
	int c;
	mach_port_t task = mach_task_self();
	kern_return_t kr;

	setvbuf(stdout, NULL, _IOLBF, 0);
	while ((c = getopt(argc, argv, "n:q")) != -1) {
		switch (c) {
		case 'n':
			n = (unsigned)strtoul(optarg, NULL, 0);
			if (n < 1 || n > MAXN) {
				fprintf(stderr, "icevm16t: -n 1..%d\n", MAXN);
				return 2;
			}
			break;
		case 'q':
			quiet = 1;
			break;
		default:
			fprintf(stderr, "usage: iceland-vm16 [-n N] [-q] [image ...]\n");
			return 2;
		}
	}

	printf("icevm16t: v1 pid %d n=%u getpagesize=%d vm_page_size=%llu vm_kernel_page_size=%llu\n", getpid(), n,
	    getpagesize(), (unsigned long long)vm_page_size, (unsigned long long)vm_kernel_page_size);

	/* ---- the slides: the executable's and dyld's (the kernel's two random numbers) */
	{
		struct tally t = { 0 };
		struct task_dyld_info di;
		mach_msg_type_number_t cnt = TASK_DYLD_INFO_COUNT;
		uint64_t mh = (uint64_t)(uintptr_t)_dyld_get_image_header(0);
		uint64_t slide = (uint64_t)_dyld_get_image_vmaddr_slide(0);
		uint64_t dyld = 0;

		kr = task_info(task, TASK_DYLD_INFO, (task_info_t)&di, &cnt);
		if (kr == KERN_SUCCESS && di.all_image_info_addr != 0) {
			const struct dyld_all_image_infos *ai =
			    (const struct dyld_all_image_infos *)(uintptr_t)di.all_image_info_addr;
			dyld = (uint64_t)(uintptr_t)ai->dyldImageLoadAddress;
		}
		printf("icevm16t: slide main=0x%llx (mod16k=0x%llx) header=0x%llx (mod16k=0x%llx) dyld=0x%llx (mod16k=0x%llx)\n",
		    (unsigned long long)slide, (unsigned long long)(slide % K16),
		    (unsigned long long)mh, (unsigned long long)(mh % K16),
		    (unsigned long long)dyld, (unsigned long long)(dyld % K16));
		tally(&t, "main slide", slide);
		tally(&t, "main header", mh);
		report("exec-slide", t.n, t.bad, t.first_bad, t.lo, t.hi);
		if (dyld != 0) {
			struct tally d = { 0 };
			tally(&d, "dyld base", dyld);
			report("dyld-base", d.n, d.bad, d.first_bad, d.lo, d.hi);
		} else {
			skip("dyld-base", "no dyldImageLoadAddress");
		}
	}

	/* ---- mach_vm_allocate anywhere */
	{
		struct tally t = { 0 };
		for (i = 0; i < n; i++) {
			mach_vm_address_t a = 0;
			wedge();
			kr = mach_vm_allocate(task, &a, size_for(i), VM_FLAGS_ANYWHERE);
			if (kr != KERN_SUCCESS) {
				printf("icevm16t:   mach_vm_allocate kr %d at %u\n", kr, i);
				break;
			}
			tally(&t, "mach_vm_allocate", a);
			if (i & 1) {
				(void)mach_vm_deallocate(task, a, size_for(i));
			}
		}
		report("vm_allocate", t.n, t.bad, t.first_bad, t.lo, t.hi);
	}

	/* ---- mach_vm_map anywhere, no mask of its own */
	{
		struct tally t = { 0 };
		for (i = 0; i < n; i++) {
			mach_vm_address_t a = 0;
			wedge();
			kr = mach_vm_map(task, &a, size_for(i), 0, VM_FLAGS_ANYWHERE, MACH_PORT_NULL, 0, FALSE,
			    VM_PROT_READ | VM_PROT_WRITE, VM_PROT_ALL, VM_INHERIT_DEFAULT);
			if (kr != KERN_SUCCESS) {
				printf("icevm16t:   mach_vm_map kr %d at %u\n", kr, i);
				break;
			}
			tally(&t, "mach_vm_map", a);
		}
		report("vm_map", t.n, t.bad, t.first_bad, t.lo, t.hi);
	}

	/* ---- mach_vm_map with VM_FLAGS_RANDOM_ADDR: the random placement */
	{
		struct tally t = { 0 };
		for (i = 0; i < n; i++) {
			mach_vm_address_t a = 0;
			kr = mach_vm_map(task, &a, size_for(i), 0, VM_FLAGS_ANYWHERE | VM_FLAGS_RANDOM_ADDR, MACH_PORT_NULL, 0,
			    FALSE, VM_PROT_READ | VM_PROT_WRITE, VM_PROT_ALL, VM_INHERIT_DEFAULT);
			if (kr != KERN_SUCCESS) {
				printf("icevm16t:   mach_vm_map random kr %d at %u\n", kr, i);
				break;
			}
			tally(&t, "random", a);
			(void)mach_vm_deallocate(task, a, size_for(i));
		}
		if (t.n) {
			report("vm_map-random", t.n, t.bad, t.first_bad, t.lo, t.hi);
		} else {
			skip("vm_map-random", "refused");
		}
	}

	/* ---- mach_vm_remap anywhere */
	{
		struct tally t = { 0 };
		mach_vm_address_t src = 0;
		kr = mach_vm_allocate(task, &src, 4 * K16, VM_FLAGS_ANYWHERE);
		for (i = 0; kr == KERN_SUCCESS && i < n; i++) {
			mach_vm_address_t a = 0;
			vm_prot_t cur, max;
			wedge();
			kr = mach_vm_remap(task, &a, K16, 0, VM_FLAGS_ANYWHERE, task, src + (i % 4) * K16, FALSE, &cur, &max,
			    VM_INHERIT_NONE);
			if (kr != KERN_SUCCESS) {
				printf("icevm16t:   mach_vm_remap kr %d at %u\n", kr, i);
				break;
			}
			tally(&t, "mach_vm_remap", a);
		}
		report("vm_remap", t.n, t.bad, t.first_bad, t.lo, t.hi);
	}

	/* ---- mmap anonymous (the placement 7d51a24 already had) */
	{
		struct tally t = { 0 };
		for (i = 0; i < n; i++) {
			void *p;
			wedge();
			p = mmap(NULL, (size_t)size_for(i), PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
			if (p == MAP_FAILED) {
				printf("icevm16t:   mmap errno %d at %u\n", errno, i);
				break;
			}
			tally(&t, "mmap", (uint64_t)(uintptr_t)p);
			if (i & 1) {
				(void)munmap(p, (size_t)size_for(i));
			}
		}
		report("mmap", t.n, t.bad, t.first_bad, t.lo, t.hi);
	}

	/* ---- mmap(MAP_JIT) */
	{
		struct tally t = { 0 };
		int e = 0;
		for (i = 0; i < n; i++) {
			void *p;
			wedge();
			p = mmap(NULL, (size_t)(K16 * (1 + i % 8)), PROT_READ | PROT_WRITE | PROT_EXEC,
			    MAP_PRIVATE | MAP_ANON | MAP_JIT, -1, 0);
			if (p == MAP_FAILED) {
				e = errno;
				break;
			}
			tally(&t, "mmap MAP_JIT", (uint64_t)(uintptr_t)p);
			if (i & 1) {
				(void)munmap(p, (size_t)(K16 * (1 + i % 8)));
			}
		}
		if (t.n) {
			if (e) {
				printf("icevm16t:   mmap MAP_JIT errno %d after %u\n", e, t.n);
			}
			report("mmap-jit", t.n, t.bad, t.first_bad, t.lo, t.hi);
		} else {
			char why[48];
			snprintf(why, sizeof(why), "errno %d", e);
			skip("mmap-jit", why);
		}
	}

	/* ---- images: dlopen N times; every image outside the shared cache must have its header on 16 KiB */
	{
		static const char *const dflt[] = { "/usr/lib/pam/pam_permit.so.2", "/usr/lib/pam/pam_deny.so.2",
			                            "/usr/lib/pam/pam_env.so.2" };
		struct tally t = { 0 };
		size_t clen = 0;
		uint64_t cbase = (uint64_t)(uintptr_t)_dyld_get_shared_cache_range(&clen);
		unsigned opened = 0, in_cache = 0;
		int nimg = argc - optind;
		const char *const *img = nimg > 0 ? (const char *const *)(argv + optind) : dflt;
		uint32_t k, cnt;

		if (nimg <= 0) {
			nimg = (int)(sizeof(dflt) / sizeof(dflt[0]));
		}
		for (i = 0; i < n; i++) {
			const char *path = img[i % (unsigned)nimg];
			void *h;
			wedge();
			h = dlopen(path, RTLD_NOW | RTLD_LOCAL);
			if (h == NULL) {
				if (i < (unsigned)nimg && !quiet) {
					printf("icevm16t:   dlopen %s: %s\n", path, dlerror());
				}
				continue;
			}
			opened++;
			/* every other handle is closed again, so the next open of that image is a new mapping */
			if (i & 1) {
				cnt = _dyld_image_count();
				for (k = 0; k < cnt; k++) {
					const char *nm = _dyld_get_image_name(k);
					if (nm != NULL && strcmp(nm, path) == 0) {
						tally(&t, path, (uint64_t)(uintptr_t)_dyld_get_image_header(k));
					}
				}
				(void)dlclose(h);
			}
		}
		cnt = _dyld_image_count();
		for (k = 0; k < cnt; k++) {
			uint64_t h = (uint64_t)(uintptr_t)_dyld_get_image_header(k);
			if (cbase != 0 && h >= cbase && h < cbase + clen) {
				in_cache++;
				continue;
			}
			tally(&t, _dyld_get_image_name(k), h);
		}
		printf("icevm16t: images: %u dlopen calls succeeded, %u loaded now, %u of them in the shared cache "
		    "(0x%llx + 0x%llx, mod16k=0x%llx: not counted)\n", opened, cnt, in_cache,
		    (unsigned long long)cbase, (unsigned long long)clen, (unsigned long long)(cbase % K16));
		if (opened) {
			report("dlopen", t.n, t.bad, t.first_bad, t.lo, t.hi);
		} else {
			report("images", t.n, t.bad, t.first_bad, t.lo, t.hi);
			skip("dlopen", "no image could be opened");
		}
	}

	/* ---- for the record only (not counted): a thread's stack and a large malloc, which user space places itself */
	{
		pthread_t th;
		uint64_t top = 0;
		void *m = malloc(8u << 20);
		if (pthread_create(&th, NULL, thread_main, &top) == 0) {
			(void)pthread_join(th, NULL);
		}
		printf("icevm16t: info: thread stack top 0x%llx (mod16k=0x%llx), malloc(8 MiB) 0x%llx (mod16k=0x%llx)\n",
		    (unsigned long long)top, (unsigned long long)(top % K16),
		    (unsigned long long)(uintptr_t)m, (unsigned long long)((uintptr_t)m % K16));
		free(m);
	}

	printf("icevm16t: RESULT %s checked=%lu bad=%lu skipped=%s\n", total_bad ? "FAIL" : "PASS", total_checked,
	    total_bad, skipped[0] ? skipped : "-");
	return total_bad ? 1 : 0;
}

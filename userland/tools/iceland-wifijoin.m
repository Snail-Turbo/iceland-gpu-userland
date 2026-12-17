// SPDX-License-Identifier: BSD-2-Clause-Patent
// iceland-wifijoin: puts the owner's Wi-Fi network into macOS's own saved networks (the System keychain item and CoreWLAN's Known
// Networks), once, so that airportd joins it by itself. INST17R7 (17 Dec 2026), our code for the iceland port.
//
// Credit: the method is yzddmr6/onepluspad-2pro-macos (BSD-2-Clause-Patent), userland/wifi-services/sm8750-wifi-join/sm8750-wifi-join.m
// (dev branch): a root-only profile file read through a validated descriptor, the passphrase handed to a child on stdin and never on
// a command line, the System.keychain "AirPort" item made for airportd (SecKeychainItemCreateFromContent, its ACL), CWAddNetworkProfile
// (what networksetup does on macOS 27.3) and a read-back of the Known Networks store (CWFKeyValueStore "com.apple.wifi.known-networks").
// What is not taken: its Sm8750Wifi sysctls (native-boot, SET20 receipts, the airportd-kick receipt) and its CoreWLAN fallback
// association (our kernel's private-record join is the fallback: icewifi_w2wait). What differs, on our rules: the profile file is
// DELETED after a verified import (opp keeps it and reads it every boot), and the off-word is `icewifi_import=0` on kern.bootargs.
//
//   /private/var/db/iceland-wifi/profile   root:wheel mode 600 in a root-owned directory with no group or other bits (placed by the
//   owner's staging step: stage-wifi-profile.sh on the PC, over ssh on stdin; never in a repository, an add-on or a log). Lines
//   `key=value`, the value to the end of the line:  ssid=NAME   security=wpa2-psk   psk=PASSPHRASE (8 to 63 printable characters)
//
// No byte of the name or the passphrase is ever printed or logged; the passphrase is never an argument or an environment value.
#import <Foundation/Foundation.h>
#import <CoreWLAN/CoreWLAN.h>
#import <Security/Security.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define PROFILE_PATH "/private/var/db/iceland-wifi/profile"

struct profile {
  uint8_t ssid[32];
  uint8_t ssid_len;
  uint8_t psk[64];
  uint8_t psk_len;
};

static void say(const char *format, ...)
{
  char line[200];
  va_list args;
  va_start(args, format);
  vsnprintf(line, sizeof line, format, args);
  va_end(args);
  const int saved_errno = errno;
  fprintf(stdout, "iceland-wifijoin: time=%lld pid=%d %s\n", (long long)time(NULL), getpid(), line);
  fflush(stdout);
  const int console = open("/dev/console", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
  if (console >= 0) {
    dprintf(console, "iceland-wifijoin: %s\n", line);
    close(console);
  }
  errno = saved_errno;
}

static void wipe(void *p, size_t n)
{
  volatile unsigned char *at = (volatile unsigned char *)p;
  while (n--) *at++ = 0;
}

static void alarm_expired(int signo)
{
  static const char line[] = "iceland-wifijoin: deadline\n";
  (void)write(STDERR_FILENO, line, sizeof line - 1);
  (void)kill(getpid(), signo);   // SA_RESETHAND: the default action, as launchd sees it
}

// icewifi_import=0 on kern.bootargs: nothing is done.
static int word_off(void)
{
  char args[1024] = {};
  size_t size = sizeof args - 2;
  if (sysctlbyname("kern.bootargs", args + 1, &size, NULL, 0)) return 0;
  args[0] = ' ';
  args[strlen(args)] = ' ';
  return strstr(args, " icewifi_import=0 ") != NULL;
}

// The file's mode and owner, checked on the open descriptor and on its directory before a byte is read (opp: safe_open).
static int safe_open(const char *path)
{
  char dir[1024];
  const size_t len = strlen(path);
  if (len >= sizeof dir) return -1;
  memcpy(dir, path, len + 1);
  char *slash = strrchr(dir, '/');
  if (!slash || slash == dir) return -1;
  *slash = 0;
  struct stat ds;
  if (lstat(dir, &ds) != 0) return errno == ENOENT ? -2 : -1;
  if (!S_ISDIR(ds.st_mode) || ds.st_uid != 0 || (ds.st_mode & 077)) {
    say("the profile's directory must be root's with mode 700: not read");
    return -1;
  }
  const int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) return errno == ENOENT ? -2 : -1;
  struct stat fs;
  if (fstat(fd, &fs) != 0 || !S_ISREG(fs.st_mode) || fs.st_uid != 0 || (fs.st_mode & 077) || fs.st_size > 4096) {
    say("the profile must be a regular file of root's with mode 600, at most 4 KiB: not read");
    close(fd);
    return -1;
  }
  return fd;
}

// Lines `key=value` (value to the end of the line, a trailing CR dropped), `#` comments and empty lines skipped. The last line must
// end with a newline (a file still being written is refused). Returns what is wrong, or NULL; never the bytes.
static const char *parse(const uint8_t *text, size_t length, struct profile *p)
{
  size_t at = 0;
  int have_sec = 0;
  memset(p, 0, sizeof *p);
  if (!length || text[length - 1] != '\n') return "the last line has no newline";
  while (at < length) {
    size_t end = at, n, eq;
    while (end < length && text[end] != '\n') ++end;
    n = end - at;
    if (n && text[at + n - 1] == '\r') --n;
    for (eq = 0; eq < n && text[at + eq] != '='; ++eq) {}
    if (n && text[at] != '#' && eq < n) {
      const uint8_t *key = text + at, *value = text + at + eq + 1;
      const size_t vn = n - eq - 1;
      if (eq == 4 && !memcmp(key, "ssid", 4)) {
        if (vn < 1 || vn > 32) return "the network name is not 1 to 32 bytes";
        memcpy(p->ssid, value, vn);
        p->ssid_len = (uint8_t)vn;
      } else if (eq == 8 && !memcmp(key, "security", 8)) {
        if (vn != 8 || memcmp(value, "wpa2-psk", 8)) return "only security=wpa2-psk is imported";
        have_sec = 1;
      } else if (eq == 3 && !memcmp(key, "psk", 3)) {
        if (vn < 8 || vn > 63) return "the passphrase is not 8 to 63 characters";
        for (size_t i = 0; i < vn; ++i)
          if (value[i] < 0x20 || value[i] > 0x7e) return "the passphrase has a character that is not printable ASCII";
        memcpy(p->psk, value, vn);
        p->psk_len = (uint8_t)vn;
      } else {
        return "a line the profile does not allow";
      }
    }
    at = end + 1;
  }
  if (!p->ssid_len || !p->psk_len || !have_sec) return "ssid, security and psk are all needed";
  return NULL;
}

// ---- CoreWLAN / Security (the same calls as opp's helper; macOS 27.3's networksetup uses CWAddNetworkProfile) ----
extern OSStatus CWAddNetworkProfile(CWNetworkProfile *, SFAuthorization *);
extern OSStatus SecTrustedApplicationCreateApplicationGroup(const char *, SecCertificateRef, SecTrustedApplicationRef *);
@interface CWFNetworkProfile : NSObject
@property (readonly) NSData *SSID;
@property (readonly) uint64_t supportedSecurityTypes;
@property (readonly, getter=isSystemMode) BOOL systemMode;
@property (readonly, getter=isAutoJoinDisabled) BOOL autoJoinDisabled;
@property (readonly) NSDate *networkDisabledUntilDate;
@property (readonly) NSString *identifier;
- (instancetype)initWithExternalForm:(NSDictionary *)form;
@end
@interface CWNetworkProfile (IcelandNativeProfile)
- (CWFNetworkProfile *)coreWiFiNetworkProfile;
@end
@interface CWFKeyValueStore : NSObject
- (instancetype)initWithType:(NSInteger)type identifier:(NSString *)identifier;
- (void)activate;
- (NSDictionary *)dictionaryRepresentation;
@end

enum saved_profile { SavedReady = 0, SavedUnavailable = 1, SavedPreserved = 2 };
enum known_profile { KnownUnavailable, KnownAbsent, KnownMatches, KnownPreserve };

static enum known_profile known_profile_state(NSDictionary *records, NSData *ssid, uint64_t mask, BOOL exact)
{
  if (!records) return KnownUnavailable;
  NSUInteger count = 0;
  BOOL matches = NO;
  Class type = NSClassFromString(@"CWFNetworkProfile");
  if (!type) return KnownUnavailable;
  for (NSString *key in records) {
    if (![key hasPrefix:@"wifi.network.ssid."] || ![records[key] isKindOfClass:NSDictionary.class]) continue;
    CWFNetworkProfile *profile = [[type alloc] initWithExternalForm:records[key]];
    if (![profile.SSID isEqualToData:ssid]) continue;
    ++count;
    const uint64_t security = profile.supportedSecurityTypes;
    matches = [profile.identifier isEqualToString:key] && profile.isSystemMode && !profile.isAutoJoinDisabled &&
              [profile.networkDisabledUntilDate timeIntervalSinceNow] <= 0 &&
              (exact ? security == mask : (security & mask) == mask);
  }
  return !count ? KnownAbsent : count == 1 && matches ? KnownMatches : KnownPreserve;
}

static CWFKeyValueStore *known_store(void)
{
  CWFKeyValueStore *store = [[NSClassFromString(@"CWFKeyValueStore") alloc]
      initWithType:1 identifier:@"com.apple.wifi.known-networks"];
  [store activate];
  return store;
}

// Create only. A credential the owner already has, including one appearing between the lookup and the creation, stays untouched.
static OSStatus add_system_credential(SecKeychainRef keychain, NSData *ssid, NSData *password)
{
  const char *applications[] = {NULL, "/usr/libexec/airportd"};
  NSMutableArray *trusted = [NSMutableArray array];
  for (unsigned i = 0; i < sizeof applications / sizeof applications[0]; ++i) {
    SecTrustedApplicationRef app = NULL;
    OSStatus status = SecTrustedApplicationCreateFromPath(applications[i], &app);
    if (status != errSecSuccess) return status;
    [trusted addObject:CFBridgingRelease(app)];
  }
  SecTrustedApplicationRef group = NULL;
  OSStatus status = SecTrustedApplicationCreateApplicationGroup("AirPort", NULL, &group);
  if (status != errSecSuccess) return status;
  [trusted addObject:CFBridgingRelease(group)];
  SecAccessRef access = NULL;
  status = SecAccessCreate(CFSTR("AirPort"), (__bridge CFArrayRef)trusted, &access);
  if (status != errSecSuccess) return status;
  const char service[] = "AirPort", kind[] = "AirPort network password";
  SecKeychainAttribute attributes[] = {
    { kSecServiceItemAttr, sizeof service - 1, (void *)service },
    { kSecAccountItemAttr, (UInt32)ssid.length, (void *)ssid.bytes },
    { kSecLabelItemAttr, (UInt32)ssid.length, (void *)ssid.bytes },
    { kSecDescriptionItemAttr, sizeof kind - 1, (void *)kind }
  };
  SecKeychainAttributeList list = { sizeof attributes / sizeof attributes[0], attributes };
  status = SecKeychainItemCreateFromContent(kSecGenericPasswordItemClass, &list, (UInt32)password.length,
                                           password.bytes, keychain, access, NULL);
  CFRelease(access);
  return status;
}

static enum saved_profile ensure_system_credential(NSData *ssid, NSString *password)
{
  if (SecKeychainSetUserInteractionAllowed(false) != errSecSuccess) return SavedUnavailable;
  SecKeychainRef keychain = NULL;
  if (SecKeychainOpen("/Library/Keychains/System.keychain", &keychain) != errSecSuccess) return SavedUnavailable;
  OSStatus status = SecKeychainUnlock(keychain, 0, NULL, false);
  NSString *stored = nil;
  if (status == errSecSuccess) status = CWKeychainFindWiFiPassword(kCWKeychainDomainSystem, ssid, &stored);
  if (status == errSecAuthFailed || status == errSecInteractionNotAllowed) {
    // Metadata only (NULL passwordData): an item the owner manages exists; no prompt, no overwrite.
    SecKeychainItemRef item = NULL;
    const OSStatus meta = SecKeychainFindGenericPassword(keychain, 7, "AirPort", (UInt32)ssid.length, ssid.bytes, NULL, NULL, &item);
    if (item) CFRelease(item);
    CFRelease(keychain);
    return meta == errSecSuccess ? SavedPreserved : SavedUnavailable;
  }
  if (status == errSecItemNotFound) {
    status = add_system_credential(keychain, ssid, [password dataUsingEncoding:NSUTF8StringEncoding]);
    if (status == errSecSuccess || status == errSecDuplicateItem)
      status = CWKeychainFindWiFiPassword(kCWKeychainDomainSystem, ssid, &stored);
  }
  CFRelease(keychain);
  if (status != errSecSuccess) return SavedUnavailable;
  return [stored isEqualToString:password] ? SavedReady : SavedPreserved;
}

static enum saved_profile provision(const struct profile *p)
{
  NSData *ssid = [NSData dataWithBytes:p->ssid length:p->ssid_len];
  CWMutableNetworkProfile *profile = [CWMutableNetworkProfile networkProfile];
  profile.ssidData = ssid;
  profile.security = kCWSecurityWPA2Personal;
  CWFNetworkProfile *native = [profile coreWiFiNetworkProfile];
  const uint64_t submitted = native.supportedSecurityTypes;
  const uint64_t compatible = 0x10;   // native WPA2 personal
  if (![native.SSID isEqualToData:ssid] || (submitted & compatible) != compatible) return SavedUnavailable;

  CWFKeyValueStore *store = known_store();
  enum known_profile known = known_profile_state([store dictionaryRepresentation], ssid, compatible, NO);
  if (known == KnownUnavailable) return SavedUnavailable;
  if (known == KnownPreserve) {
    say("known networks: this name is already there and is kept as it is");
    return SavedPreserved;
  }
  NSString *password = [[NSString alloc] initWithBytes:p->psk length:p->psk_len encoding:NSUTF8StringEncoding];
  const enum saved_profile credential = ensure_system_credential(ssid, password);
  say("system credential: %s", credential == SavedReady ? "verified" : credential == SavedPreserved ? "preserved" : "unavailable");
  if (credential != SavedReady) return credential;
  if (known == KnownMatches) {
    say("native known=existing-verified");
    return SavedReady;
  }
  if (CWAddNetworkProfile(profile, nil) != errSecSuccess) {
    say("native known=add-failed");
    return SavedUnavailable;
  }
  store = known_store();
  for (unsigned attempt = 0; attempt < 8; ++attempt) {
    if (known_profile_state([store dictionaryRepresentation], ssid, submitted, YES) == KnownMatches) {
      say("native known=added-verified");
      return SavedReady;
    }
    if (attempt < 7) sleep(1);
  }
  say("native known=readback-failed");
  return SavedUnavailable;
}

// The child: the validated file arrives on stdin (so stdio keeps no extra copy of the secret); bounded by its own alarm.
static int provision_from_stdin(void)
{
  alarm(25);
  uint8_t bytes[4097];
  size_t length = 0;
  ssize_t n;
  do {
    n = read(STDIN_FILENO, bytes + length, sizeof bytes - length);
    if (n > 0) length += (size_t)n;
  } while (length < sizeof bytes && (n > 0 || (n < 0 && errno == EINTR)));
  struct profile p;
  const char *problem = !length || length == sizeof bytes || n < 0 ? "read" : parse(bytes, length, &p);
  wipe(bytes, sizeof bytes);
  int result = SavedUnavailable;
  if (!problem) {
    @autoreleasepool { result = provision(&p); }
  }
  wipe(&p, sizeof p);
  return result;
}

static enum saved_profile provision_from_file(char *executable, int fd)
{
  extern char **environ;
  posix_spawn_file_actions_t actions;
  if (lseek(fd, 0, SEEK_SET) < 0 || posix_spawn_file_actions_init(&actions)) return SavedUnavailable;
  char *args[] = { executable, "--provision-stdin", NULL };
  pid_t pid;
  int error = posix_spawn_file_actions_adddup2(&actions, fd, STDIN_FILENO);
  if (!error) error = posix_spawn(&pid, executable, &actions, NULL, args, environ);
  posix_spawn_file_actions_destroy(&actions);
  if (error) return SavedUnavailable;
  int status;
  pid_t waited;
  do {
    waited = waitpid(pid, &status, 0);
  } while (waited < 0 && errno == EINTR);
  if (waited != pid || !WIFEXITED(status)) return SavedUnavailable;
  const int result = WEXITSTATUS(status);
  return result == SavedReady ? SavedReady : result == SavedPreserved ? SavedPreserved : SavedUnavailable;
}

// After a verified import the secret has no further use here (the System keychain holds the passphrase for airportd): zeroed, then removed.
static void remove_profile(const char *path)
{
  struct stat st;
  const int fd = open(path, O_WRONLY | O_NOFOLLOW | O_CLOEXEC);
  if (fd >= 0) {
    if (!fstat(fd, &st) && S_ISREG(st.st_mode) && st.st_size > 0 && st.st_size <= 4096) {
      char zero[4096] = {};
      (void)write(fd, zero, (size_t)st.st_size);
      (void)fsync(fd);
    }
    close(fd);
  }
  say("profile file %s", unlink(path) == 0 ? "removed" : "NOT removed");
}

int main(int argc, char **argv)
{
  if (geteuid() != 0) {
    fprintf(stderr, "iceland-wifijoin: run as root\n");
    return 1;
  }
  if (argc == 2 && !strcmp(argv[1], "--provision-stdin")) return provision_from_stdin();
  say("start");
  if (word_off()) {
    say("icewifi_import=0 on the line: nothing done");
    return 0;
  }
  const int fd = safe_open(PROFILE_PATH);
  if (fd == -2) {
    say("no profile file: nothing to import (the staging step is not done)");
    return 0;
  }
  if (fd < 0) return 1;
  static char text[4097];
  const ssize_t got = pread(fd, text, sizeof text, 0);
  struct profile p;
  const char *problem = got <= 0 || got == sizeof text ? "empty or too long" : parse((const uint8_t *)text, (size_t)got, &p);
  wipe(text, sizeof text);
  wipe(&p, sizeof p);   // only the check: the child parses its own copy
  if (problem) {
    close(fd);
    say("the profile is not usable: %s; nothing done", problem);
    return 1;
  }
  struct sigaction action = {};
  action.sa_handler = alarm_expired;
  action.sa_flags = SA_RESETHAND;
  sigemptyset(&action.sa_mask);
  sigaction(SIGALRM, &action, NULL);
  alarm(480);
  enum saved_profile saved = SavedUnavailable;
  // The saved-network store needs airportd, CoreWiFi and the System keychain: tried every 10 s for up to 8 minutes.
  for (unsigned attempt = 1; attempt <= 46; ++attempt) {
    saved = provision_from_file(argv[0], fd);
    say("import attempt %u: %s", attempt, saved == SavedReady ? "verified" : saved == SavedPreserved ? "preserved" : "unavailable");
    if (saved != SavedUnavailable) break;
    sleep(10);
  }
  close(fd);
  if (saved == SavedReady) {
    remove_profile(PROFILE_PATH);
    say("done: airportd joins the saved network by itself");
    return 0;
  }
  say(saved == SavedPreserved ? "done: a saved network of this name exists and was kept; the profile file stays for the owner to remove"
                              : "not imported; the profile file stays, tried again at the next boot");
  return saved == SavedPreserved ? 0 : 1;
}
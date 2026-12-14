// kanata-hotplug: run a command whenever a keyboard is attached or detached.
//
// kanata 1.11 enumerates keyboards once at startup and has no hotplug: a board
// plugged in later is never grabbed, and losing a seized board mid-session can
// leave input wedged. This watches IOKit for keyboard
// arrival/termination and, once the burst settles, runs argv[1..] — the nix
// side passes a "restart kanata if it is running" command.
//
// Uses IOKit service notifications only; no device is opened, so this needs no
// Input Monitoring grant and does not compete with kanata's exclusive seize.

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/hid/IOHIDKeys.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>

extern char **environ;

// A keyboard dock or monitor hub detaches several interfaces at once, and the
// keyboard's own interfaces re-match one by one; wait for that to go quiet.
static const CFTimeInterval kSettleSeconds = 2.0;

static char **g_cmd;
static CFRunLoopTimerRef g_timer;

static void logf_(const char *fmt, const char *arg) {
  char ts[32];
  time_t now = time(NULL);
  strftime(ts, sizeof ts, "%Y-%m-%d %H:%M:%S", localtime(&now));
  printf("%s ", ts);
  printf(fmt, arg);
  printf("\n");
  fflush(stdout);
}

// The Karabiner virtual keyboard is kanata's own output device. It re-attaches
// whenever the driver daemon restarts or the Mac wakes; reacting to it would
// restart kanata in response to kanata. Matched on pqrs' vendor id as well as
// the name, in case Product is not yet populated at first-match time.
static const int kPqrsVendorID = 5824;

static int is_virtual(io_service_t svc, char *name, size_t len) {
  name[0] = '\0';
  int vendor = 0;
  CFTypeRef vid = IORegistryEntryCreateCFProperty(
      svc, CFSTR(kIOHIDVendorIDKey), kCFAllocatorDefault, 0);
  if (vid) {
    if (CFGetTypeID(vid) == CFNumberGetTypeID())
      CFNumberGetValue(vid, kCFNumberIntType, &vendor);
    CFRelease(vid);
  }
  if (vendor == kPqrsVendorID)
    return 1;
  CFTypeRef product = IORegistryEntryCreateCFProperty(
      svc, CFSTR(kIOHIDProductKey), kCFAllocatorDefault, 0);
  if (product) {
    if (CFGetTypeID(product) == CFStringGetTypeID())
      CFStringGetCString(product, name, (CFIndex)len, kCFStringEncodingUTF8);
    CFRelease(product);
  }
  return strstr(name, "Karabiner") != NULL;
}

static void fire(CFRunLoopTimerRef timer, void *info) {
  (void)timer;
  (void)info;
  logf_("keyboards changed; running %s", g_cmd[0]);
  pid_t pid;
  if (posix_spawn(&pid, g_cmd[0], NULL, NULL, g_cmd, environ) != 0) {
    perror("posix_spawn");
    return;
  }
  int status;
  waitpid(pid, &status, 0);
}

static void drain(void *refcon, io_iterator_t it) {
  const char *what = refcon;
  int relevant = 0;
  io_service_t svc;
  char name[256];
  while ((svc = IOIteratorNext(it))) {
    if (!is_virtual(svc, name, sizeof name)) {
      logf_(what, name[0] ? name : "(unnamed)");
      relevant = 1;
    }
    IOObjectRelease(svc);
  }
  if (relevant)
    CFRunLoopTimerSetNextFireDate(g_timer,
                                  CFAbsoluteTimeGetCurrent() + kSettleSeconds);
}

static CFMutableDictionaryRef keyboard_matching(void) {
  CFMutableDictionaryRef match = IOServiceMatching(kIOHIDDeviceKey);
  int page = 1 /* kHIDPage_GenericDesktop */, usage = 6 /* kHIDUsage_GD_Keyboard */;
  CFNumberRef p = CFNumberCreate(NULL, kCFNumberIntType, &page);
  CFNumberRef u = CFNumberCreate(NULL, kCFNumberIntType, &usage);
  CFDictionarySetValue(match, CFSTR(kIOHIDPrimaryUsagePageKey), p);
  CFDictionarySetValue(match, CFSTR(kIOHIDPrimaryUsageKey), u);
  CFRelease(p);
  CFRelease(u);
  return match;
}

int main(int argc, char **argv) {
  if (argc < 2 || argv[1][0] != '/') {
    fprintf(stderr, "usage: %s /absolute/command [args...]\n", argv[0]);
    return 2;
  }
  g_cmd = argv + 1;

  // Parked far in the future; drain() pulls it forward on each relevant event,
  // so a burst of events collapses into one run.
  g_timer = CFRunLoopTimerCreate(NULL, CFAbsoluteTimeGetCurrent() + 1e9, 1e9, 0,
                                 0, fire, NULL);
  CFRunLoopAddTimer(CFRunLoopGetCurrent(), g_timer, kCFRunLoopDefaultMode);

  IONotificationPortRef port = IONotificationPortCreate(kIOMainPortDefault);
  CFRunLoopAddSource(CFRunLoopGetCurrent(),
                     IONotificationPortGetRunLoopSource(port),
                     kCFRunLoopDefaultMode);

  io_iterator_t added, removed;
  // Each call consumes one reference to the matching dictionary.
  IOServiceAddMatchingNotification(port, kIOFirstMatchNotification,
                                   keyboard_matching(), drain,
                                   "attached: %s", &added);
  IOServiceAddMatchingNotification(port, kIOTerminatedNotification,
                                   keyboard_matching(), drain,
                                   "detached: %s", &removed);

  // Arm the iterators. What is already present at startup is kanata's own
  // starting set, so list it without scheduling a restart.
  io_service_t svc;
  char name[256];
  while ((svc = IOIteratorNext(added))) {
    if (!is_virtual(svc, name, sizeof name))
      logf_("present: %s", name[0] ? name : "(unnamed)");
    IOObjectRelease(svc);
  }
  while ((svc = IOIteratorNext(removed)))
    IOObjectRelease(svc);

  logf_("watching for keyboard changes; action: %s", g_cmd[0]);
  CFRunLoopRun();
  return 0;
}

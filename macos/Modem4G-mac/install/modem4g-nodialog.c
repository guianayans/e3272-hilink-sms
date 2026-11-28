// Modem4G — suprime o aviso "The disk was not readable" do CD virtual do modem Huawei.
// Fica rodando (LaunchAgent) e, quando o disco do Huawei aparece, faz "claim" dele via
// DiskArbitration — o macOS então NÃO mostra o diálogo. Não ejeta (não atrapalha o switch).
#include <DiskArbitration/DiskArbitration.h>
#include <CoreFoundation/CoreFoundation.h>
#include <string.h>

static void onClaim(DADiskRef disk, DADissenterRef dissenter, void *ctx) { (void)disk; (void)dissenter; (void)ctx; }

static int isHuawei(DADiskRef disk) {
    CFDictionaryRef d = DADiskCopyDescription(disk);
    if (!d) return 0;
    int hit = 0;
    char buf[160];
    const void *keys[2] = { kDADiskDescriptionDeviceVendorKey, kDADiskDescriptionDeviceModelKey };
    for (int i = 0; i < 2 && !hit; i++) {
        CFStringRef s = (CFStringRef)CFDictionaryGetValue(d, keys[i]);
        if (s && CFGetTypeID(s) == CFStringGetTypeID()) {
            buf[0] = 0;
            if (CFStringGetCString(s, buf, sizeof(buf), kCFStringEncodingUTF8)) {
                if (strcasestr(buf, "HUAWEI") || strcasestr(buf, "Mass Storage")) hit = 1;
            }
        }
    }
    CFRelease(d);
    return hit;
}

static void diskAppeared(DADiskRef disk, void *context) {
    DASessionRef session = (DASessionRef)context;
    if (!isHuawei(disk)) return;
    // claim e SEGURA -> suprime o diálogo "não legível". Não ejeta (não quebra o switch).
    // Quando o switch troca o modo, o disco some e o claim é liberado sozinho.
    DADiskClaim(disk, kDADiskClaimOptionDefault, NULL, NULL, onClaim, NULL);
    (void)session;
}

int main(void) {
    DASessionRef session = DASessionCreate(kCFAllocatorDefault);
    if (!session) return 1;
    // só discos inteiros (CD media)
    CFMutableDictionaryRef match = CFDictionaryCreateMutable(kCFAllocatorDefault, 0,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(match, kDADiskDescriptionMediaWholeKey, kCFBooleanTrue);
    DARegisterDiskAppearedCallback(session, match, diskAppeared, session);
    CFRelease(match);
    DASessionScheduleWithRunLoop(session, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
    CFRunLoopRun();
    return 0;
}

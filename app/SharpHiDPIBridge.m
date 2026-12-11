#import "SharpHiDPIBridge.h"
#import <objc/runtime.h>

// Private CoreGraphics Virtual Display SPI (present in macOS 11+ through macOS 26 Tahoe)
@interface CGVirtualDisplayMode : NSObject
@property (readonly, nonatomic) unsigned int width;
@property (readonly, nonatomic) unsigned int height;
@property (readonly, nonatomic) double refreshRate;
- (instancetype)initWithWidth:(unsigned int)width
                       height:(unsigned int)height
                  refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property (nonatomic) unsigned int hiDPI;
@property (retain, nonatomic) NSArray<CGVirtualDisplayMode *> *modes;
@end

@interface CGVirtualDisplayDescriptor : NSObject
@property (retain, nonatomic) NSString *name;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) CGPoint redPrimary;
@property (nonatomic) CGPoint greenPrimary;
@property (nonatomic) CGPoint bluePrimary;
@property (nonatomic) CGPoint whitePoint;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int vendorID;
@property (nonatomic) unsigned int serialNum;
@property (retain, nonatomic) dispatch_queue_t queue;
@property (copy, nonatomic) void (^terminationHandler)(id, id);
@end

@interface CGVirtualDisplay : NSObject
@property (readonly, nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

@implementation SharpHiDPIStatus
@end

@interface SharpHiDPIManager ()
@property (nonatomic, strong, nullable) CGVirtualDisplay *virtualDisplay;
@property (nonatomic, assign) CGDirectDisplayID physicalDisplayID;
@property (nonatomic, assign, nullable) CGDisplayModeRef savedPhysicalMode;
@property (nonatomic, assign) NSInteger targetWidth;
@property (nonatomic, assign) NSInteger targetHeight;
@end

@implementation SharpHiDPIManager

+ (instancetype)sharedManager {
    static SharpHiDPIManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SharpHiDPIManager alloc] init];
    });
    return instance;
}

- (void)dealloc {
    [self disableHiDPI];
    if (_savedPhysicalMode) {
        CGDisplayModeRelease(_savedPhysicalMode);
        _savedPhysicalMode = NULL;
    }
}

- (CGDirectDisplayID)findPhysicalDisplayExcluding:(CGDirectDisplayID)excludedID {
    CGDirectDisplayID displays[16];
    uint32_t count = 0;
    if (CGGetOnlineDisplayList(16, displays, &count) != kCGErrorSuccess || count == 0) {
        return CGMainDisplayID();
    }

    // Prefer built-in panel (e.g., laptop Color LCD)
    for (uint32_t i = 0; i < count; i++) {
        if (displays[i] == excludedID) continue;
        if (CGDisplayIsBuiltin(displays[i])) {
            return displays[i];
        }
    }
    // Fallback to first non-virtual online display
    for (uint32_t i = 0; i < count; i++) {
        if (displays[i] == excludedID) continue;
        return displays[i];
    }
    return CGMainDisplayID();
}

- (nullable CGDisplayModeRef)copyBestNativeModeForDisplay:(CGDirectDisplayID)displayID {
    NSDictionary *opts = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES };
    CFArrayRef modes = CGDisplayCopyAllDisplayModes(displayID, (__bridge CFDictionaryRef)opts);
    if (!modes) return NULL;

    CGDisplayModeRef best = NULL;
    size_t bestPixels = 0;
    double bestRefresh = -1.0;

    CFIndex n = CFArrayGetCount(modes);
    for (CFIndex i = 0; i < n; i++) {
        CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
        size_t w = CGDisplayModeGetWidth(m);
        size_t h = CGDisplayModeGetHeight(m);
        size_t pw = CGDisplayModeGetPixelWidth(m);
        size_t ph = CGDisplayModeGetPixelHeight(m);
        double r = CGDisplayModeGetRefreshRate(m);

        // Prefer 1x native scanout mode with highest physical pixel area (e.g. 1920x1080)
        if (pw == w && ph == h) {
            size_t area = pw * ph;
            if (area > bestPixels || (area == bestPixels && r > bestRefresh)) {
                bestPixels = area;
                bestRefresh = r;
                best = m;
            }
        }
    }

    if (best) {
        CGDisplayModeRetain(best);
    }
    CFRelease(modes);
    return best;
}

- (nullable CGDisplayModeRef)copyHiDPIModeForDisplay:(CGDirectDisplayID)displayID
                                               width:(NSInteger)width
                                              height:(NSInteger)height {
    NSDictionary *opts = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES };
    CFArrayRef modes = CGDisplayCopyAllDisplayModes(displayID, (__bridge CFDictionaryRef)opts);
    if (!modes) return NULL;

    CGDisplayModeRef match = NULL;
    CFIndex n = CFArrayGetCount(modes);
    for (CFIndex i = 0; i < n; i++) {
        CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
        NSInteger w = (NSInteger)CGDisplayModeGetWidth(m);
        NSInteger h = (NSInteger)CGDisplayModeGetHeight(m);
        NSInteger pw = (NSInteger)CGDisplayModeGetPixelWidth(m);
        NSInteger ph = (NSInteger)CGDisplayModeGetPixelHeight(m);

        if (w == width && h == height && pw == width * 2 && ph == height * 2) {
            match = m;
            break;
        }
    }

    if (match) {
        CGDisplayModeRetain(match);
    }
    CFRelease(modes);
    return match;
}

- (BOOL)ensureVirtualDisplayWithPhysical:(CGDirectDisplayID)physID
                                   error:(NSString * _Nullable * _Nullable)errorOut {
    if (self.virtualDisplay && self.virtualDisplay.displayID != kCGNullDirectDisplay) {
        return YES;
    }

    Class descCls = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class vdCls = NSClassFromString(@"CGVirtualDisplay");
    Class settingsCls = NSClassFromString(@"CGVirtualDisplaySettings");
    Class modeCls = NSClassFromString(@"CGVirtualDisplayMode");

    if (!descCls || !vdCls || !settingsCls || !modeCls) {
        if (errorOut) *errorOut = @"CGVirtualDisplay SPI is unavailable on this macOS version.";
        return NO;
    }

    CGSize physMM = CGDisplayScreenSize(physID);
    if (physMM.width < 50.0 || physMM.height < 50.0) {
        physMM = CGSizeMake(309.0, 174.0);
    }

    CGVirtualDisplayDescriptor *desc = [[descCls alloc] init];
    desc.name = @"SharpScaler HiDPI";
    // Keep ceiling compact (3360x1890 max, well below 4K) to minimize WindowServer surface overhead on Intel iGPU
    desc.maxPixelsWide = 3360;
    desc.maxPixelsHigh = 1890;
    desc.sizeInMillimeters = physMM;
    // Standard sRGB primaries so mirrored colors match laptop LCD accurately
    desc.redPrimary   = CGPointMake(0.6400, 0.3300);
    desc.greenPrimary = CGPointMake(0.3000, 0.6000);
    desc.bluePrimary  = CGPointMake(0.1500, 0.0600);
    desc.whitePoint   = CGPointMake(0.3127, 0.3290);
    desc.vendorID  = 0x55AA;
    desc.productID = 0x5501;
    desc.serialNum = 0x0001;
    desc.queue = dispatch_get_main_queue();

    __weak typeof(self) weakSelf = self;
    desc.terminationHandler = ^(id disp, id err) {
        (void)disp;
        (void)err;
        weakSelf.virtualDisplay = nil;
    };

    CGVirtualDisplay *vd = [[vdCls alloc] initWithDescriptor:desc];
    if (!vd || vd.displayID == kCGNullDirectDisplay) {
        if (errorOut) *errorOut = @"Failed to allocate CGVirtualDisplay.";
        return NO;
    }

    CGVirtualDisplaySettings *settings = [[settingsCls alloc] init];
    settings.hiDPI = 1;
    settings.modes = @[
        [[modeCls alloc] initWithWidth:1280 height:720  refreshRate:60.0],
        [[modeCls alloc] initWithWidth:1344 height:756  refreshRate:60.0],
        [[modeCls alloc] initWithWidth:1440 height:810  refreshRate:60.0],
        [[modeCls alloc] initWithWidth:1536 height:864  refreshRate:60.0],
        [[modeCls alloc] initWithWidth:1600 height:900  refreshRate:60.0],
        [[modeCls alloc] initWithWidth:1680 height:945  refreshRate:60.0],
    ];

    if (![vd applySettings:settings]) {
        if (errorOut) *errorOut = @"CGVirtualDisplay applySettings failed.";
        return NO;
    }

    self.virtualDisplay = vd;
    return YES;
}

- (BOOL)enableHiDPIWithWidth:(NSInteger)width
                      height:(NSInteger)height
                       error:(NSString * _Nullable * _Nullable)errorOut {
    CGDirectDisplayID existingVD = self.virtualDisplay ? self.virtualDisplay.displayID : kCGNullDirectDisplay;
    CGDirectDisplayID physID = [self findPhysicalDisplayExcluding:existingVD];
    if (physID == kCGNullDirectDisplay) {
        if (errorOut) *errorOut = @"No physical display found.";
        return NO;
    }

    // Save the user's pre-HiDPI mode once so Disable restores it cleanly
    if (!self.virtualDisplay) {
        if (self.savedPhysicalMode) {
            CGDisplayModeRelease(self.savedPhysicalMode);
            self.savedPhysicalMode = NULL;
        }
        self.savedPhysicalMode = CGDisplayCopyDisplayMode(physID);
        self.physicalDisplayID = physID;
    }

    BOOL freshlyCreated = (self.virtualDisplay == nil);
    if (![self ensureVirtualDisplayWithPhysical:physID error:errorOut]) {
        return NO;
    }

    CGDirectDisplayID vdID = self.virtualDisplay.displayID;
    CGDisplayModeRef hiDPIMode = NULL;

    // Wait briefly for WindowServer to publish the virtual display's HiDPI modes (up to ~1.2s)
    int maxAttempts = freshlyCreated ? 24 : 6;
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
        hiDPIMode = [self copyHiDPIModeForDisplay:vdID width:width height:height];
        if (hiDPIMode) break;
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }

    if (!hiDPIMode) {
        if (errorOut) {
            *errorOut = [NSString stringWithFormat:@"HiDPI mode %ldx%ld (2x) did not appear on virtual display.", (long)width, (long)height];
        }
        if (freshlyCreated) {
            self.virtualDisplay = nil;
        }
        return NO;
    }

    CGDisplayModeRef nativePhysMode = [self copyBestNativeModeForDisplay:physID];

    CGDisplayConfigRef cfg = NULL;
    CGError err = CGBeginDisplayConfiguration(&cfg);
    if (err != kCGErrorSuccess || !cfg) {
        CGDisplayModeRelease(hiDPIMode);
        if (nativePhysMode) CGDisplayModeRelease(nativePhysMode);
        if (errorOut) *errorOut = [NSString stringWithFormat:@"CGBeginDisplayConfiguration failed (%d).", err];
        return NO;
    }

    // 1. Configure virtual display to crisp 2x HiDPI resolution (e.g. 1344x756 @ 2688x1512)
    CGConfigureDisplayWithDisplayMode(cfg, vdID, hiDPIMode, NULL);
    // 2. Drive physical LCD at native 1920x1080 (bypasses blurry hardware Panel Fitter upscaling!)
    if (nativePhysMode) {
        CGConfigureDisplayWithDisplayMode(cfg, physID, nativePhysMode, NULL);
    }
    // 3. Mirror physical LCD to the SharpScaler HiDPI master display (session-only = safe on reboot!)
    CGConfigureDisplayMirrorOfDisplay(cfg, physID, vdID);

    err = CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession);
    if (err != kCGErrorSuccess) {
        CGDisplayModeRelease(hiDPIMode);
        if (nativePhysMode) CGDisplayModeRelease(nativePhysMode);
        if (errorOut) *errorOut = [NSString stringWithFormat:@"CGCompleteDisplayConfiguration failed (%d).", err];
        return NO;
    }

    // Verify physical display kept native scanout resolution after mirroring settled
    if (nativePhysMode) {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.15]];
        CGDisplayModeRef curPhys = CGDisplayCopyDisplayMode(physID);
        if (curPhys) {
            size_t curPW = CGDisplayModeGetPixelWidth(curPhys);
            size_t natPW = CGDisplayModeGetPixelWidth(nativePhysMode);
            CGDisplayModeRelease(curPhys);
            if (curPW != natPW) {
                CGDisplayConfigRef cfg2 = NULL;
                if (CGBeginDisplayConfiguration(&cfg2) == kCGErrorSuccess && cfg2) {
                    CGConfigureDisplayWithDisplayMode(cfg2, physID, nativePhysMode, NULL);
                    CGCompleteDisplayConfiguration(cfg2, kCGConfigureForSession);
                }
            }
        }
        CGDisplayModeRelease(nativePhysMode);
    }

    CGDisplayModeRelease(hiDPIMode);
    self.targetWidth = width;
    self.targetHeight = height;
    return YES;
}

- (void)disableHiDPI {
    if (!self.virtualDisplay) return;

    CGDirectDisplayID physID = self.physicalDisplayID != kCGNullDirectDisplay
        ? self.physicalDisplayID
        : [self findPhysicalDisplayExcluding:self.virtualDisplay.displayID];

    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess && cfg) {
        CGConfigureDisplayMirrorOfDisplay(cfg, physID, kCGNullDirectDisplay);
        if (self.savedPhysicalMode) {
            CGConfigureDisplayWithDisplayMode(cfg, physID, self.savedPhysicalMode, NULL);
        }
        CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession);
    }

    self.virtualDisplay = nil;
    self.targetWidth = 0;
    self.targetHeight = 0;
}

- (SharpHiDPIStatus *)currentStatus {
    SharpHiDPIStatus *st = [[SharpHiDPIStatus alloc] init];
    CGDirectDisplayID vdID = self.virtualDisplay ? self.virtualDisplay.displayID : kCGNullDirectDisplay;
    CGDirectDisplayID physID = (self.physicalDisplayID != kCGNullDirectDisplay)
        ? self.physicalDisplayID
        : [self findPhysicalDisplayExcluding:vdID];

    st.virtualDisplayID = vdID;
    st.physicalDisplayID = physID;
    st.active = (self.virtualDisplay != nil && vdID != kCGNullDirectDisplay);

    CGDisplayModeRef physMode = CGDisplayCopyDisplayMode(physID);
    if (physMode) {
        st.physicalWidth  = (NSInteger)CGDisplayModeGetPixelWidth(physMode);
        st.physicalHeight = (NSInteger)CGDisplayModeGetPixelHeight(physMode);
        CGDisplayModeRelease(physMode);
    }

    if (st.active) {
        CGDisplayModeRef vdMode = CGDisplayCopyDisplayMode(vdID);
        if (vdMode) {
            st.logicalWidth  = (NSInteger)CGDisplayModeGetWidth(vdMode);
            st.logicalHeight = (NSInteger)CGDisplayModeGetHeight(vdMode);
            st.backingWidth  = (NSInteger)CGDisplayModeGetPixelWidth(vdMode);
            st.backingHeight = (NSInteger)CGDisplayModeGetPixelHeight(vdMode);
            CGDisplayModeRelease(vdMode);
        } else {
            st.logicalWidth  = self.targetWidth;
            st.logicalHeight = self.targetHeight;
            st.backingWidth  = self.targetWidth * 2;
            st.backingHeight = self.targetHeight * 2;
        }
        st.summary = [NSString stringWithFormat:@"ACTIVE %ldx%ld (2x %ldx%ld) -> Panel %ldx%ld",
                      (long)st.logicalWidth, (long)st.logicalHeight,
                      (long)st.backingWidth, (long)st.backingHeight,
                      (long)st.physicalWidth, (long)st.physicalHeight];
    } else {
        CGDisplayModeRef curMode = CGDisplayCopyDisplayMode(physID);
        if (curMode) {
            st.logicalWidth  = (NSInteger)CGDisplayModeGetWidth(curMode);
            st.logicalHeight = (NSInteger)CGDisplayModeGetHeight(curMode);
            st.backingWidth  = (NSInteger)CGDisplayModeGetPixelWidth(curMode);
            st.backingHeight = (NSInteger)CGDisplayModeGetPixelHeight(curMode);
            CGDisplayModeRelease(curMode);
        }
        st.summary = [NSString stringWithFormat:@"OFF (Direct %ldx%ld @ %.0fx)",
                      (long)st.logicalWidth, (long)st.logicalHeight,
                      st.logicalWidth > 0 ? (double)st.backingWidth / (double)st.logicalWidth : 1.0];
    }

    return st;
}

@end

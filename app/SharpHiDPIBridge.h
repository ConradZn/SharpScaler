#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

@interface SharpHiDPIStatus : NSObject
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) CGDirectDisplayID virtualDisplayID;
@property (nonatomic, assign) CGDirectDisplayID physicalDisplayID;
@property (nonatomic, assign) NSInteger logicalWidth;
@property (nonatomic, assign) NSInteger logicalHeight;
@property (nonatomic, assign) NSInteger backingWidth;
@property (nonatomic, assign) NSInteger backingHeight;
@property (nonatomic, assign) NSInteger physicalWidth;
@property (nonatomic, assign) NSInteger physicalHeight;
@property (nonatomic, copy) NSString *summary;
@end

@interface SharpHiDPIManager : NSObject

+ (instancetype)sharedManager;

/// Enables (or switches) the built-in 2x HiDPI virtual Retina display mirrored onto the native physical panel.
/// Returns YES on success and populates errorOut with a human-readable diagnostic on failure.
- (BOOL)enableHiDPIWithWidth:(NSInteger)width
                      height:(NSInteger)height
                       error:(NSString * _Nullable * _Nullable)errorOut;

/// Cleanly unmirrors the physical display, restores its previous mode, and tears down the virtual display.
- (void)disableHiDPI;

/// Returns live status of the HiDPI virtual display and physical panel scanout.
- (SharpHiDPIStatus *)currentStatus;

@end

NS_ASSUME_NONNULL_END

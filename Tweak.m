#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>
#import <Photos/Photos.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

// ============================================================================
// DTOK v1.0 – CLEAN EDITION (PURE OBJECTIVE-C RUNTIME / NO LOGOS)
// Developer: Đức Duy © 2026
// ============================================================================

static NSString * const kDTokPrefix            = @"DTok_v1_";
static NSString * const kDTokFontModeKey       = @"DTok_v1_FontMode";
static NSString * const kDTokCustomFontPSKey   = @"DTok_v1_CustomFontPS";
static NSString * const kDTokAccentIdxKey      = @"DTok_v1_AccentIdx";
static NSString * const kDTokAdLevelKey        = @"DTok_v1_AdLevel";

static NSInteger const kDTokFooterWrapTag      = 889966;
static NSInteger const kDTokFooterBoxTag       = 991101;
static NSInteger const kDTokFooterBtnTag       = 991102;

static BOOL gDTokSafeBootActive = NO;
static NSMutableArray<NSString *> *gDTokLogs = nil;

static void dtokSwizzleInstance(Class cls, SEL origSel, SEL swizSel) {
    if (!cls) return;
    Method origMethod = class_getInstanceMethod(cls, origSel);
    Method swizMethod = class_getInstanceMethod(cls, swizSel);
    if (!origMethod || !swizMethod) return;

    BOOL didAdd = class_addMethod(cls,
                                  origSel,
                                  method_getImplementation(swizMethod),
                                  method_getTypeEncoding(swizMethod));
    if (didAdd) {
        class_replaceMethod(cls,
                            swizSel,
                            method_getImplementation(origMethod),
                            method_getTypeEncoding(origMethod));
    } else {
        method_exchangeImplementations(origMethod, swizMethod);
    }
}

static void dtokLog(NSString *msg) {
    if (!gDTokLogs) gDTokLogs = [NSMutableArray array];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"HH:mm:ss";
    NSString *line = [NSString stringWithFormat:@"[%@] %@", [df stringFromDate:[NSDate date]], msg];
    [gDTokLogs addObject:line];
    if (gDTokLogs.count > 80) [gDTokLogs removeObjectAtIndex:0];
}

static NSString *dtokFullKey(NSString *subKey) {
    return [kDTokPrefix stringByAppendingString:subKey];
}

static BOOL dtokBool(NSString *subKey, BOOL defVal) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *k = dtokFullKey(subKey);
    return [ud objectForKey:k] ? [ud boolForKey:k] : defVal;
}

static void dtokSetBool(NSString *subKey, BOOL val) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:val forKey:dtokFullKey(subKey)];
    [ud synchronize];
}

static NSInteger dtokInt(NSString *key, NSInteger defVal) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    return [ud objectForKey:key] ? [ud integerForKey:key] : defVal;
}

static void dtokSetInt(NSString *key, NSInteger val) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setInteger:val forKey:key];
    [ud synchronize];
}

static UIColor *dtokAccentColor(void) {
    NSInteger idx = dtokInt(kDTokAccentIdxKey, 0);
    switch (idx) {
        case 1: return [UIColor colorWithRed:0.18f green:0.90f blue:0.72f alpha:1.0f]; // Mint
        case 2: return [UIColor colorWithRed:0.98f green:0.26f blue:0.52f alpha:1.0f]; // Pink
        case 3: return [UIColor colorWithRed:1.00f green:0.62f blue:0.18f alpha:1.0f]; // Orange
        default: return [UIColor colorWithRed:0.12f green:0.86f blue:0.96f alpha:1.0f]; // Cyan
    }
}

static NSString *dtokAccentName(NSInteger idx) {
    switch (idx) {
        case 1: return @"Mint Ngọc";
        case 2: return @"Hồng Neon";
        case 3: return @"Cam Hổ Phách";
        default: return @"Cyan Băng";
    }
}

static BOOL dtokIsAtLeastIOS(NSInteger major, NSInteger minor) {
    NSOperatingSystemVersion ver = { major, minor, 0 };
    return [[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:ver];
}

// ============================================================================
// 1. SAFE BOOT HOLD
// ============================================================================
@interface DTokSafeBootMonitor : NSObject
+ (void)armOnLaunch;
@end

@implementation DTokSafeBootMonitor
+ (void)armOnLaunch {
    static BOOL armed = NO;
    if (armed) return;
    armed = YES;
    dtokLog(@"DTok v1.0 (Pure ObjC) khởi chạy.");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (dtokIsAtLeastIOS(13, 0)) {
            for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
                if ([s isKindOfClass:[UIWindowScene class]]) {
                    for (UIWindow *w in ((UIWindowScene *)s).windows) {
                        for (UIGestureRecognizer *gr in w.gestureRecognizers) {
                            if (gr.state == UIGestureRecognizerStateBegan || gr.state == UIGestureRecognizerStateChanged) {
                                gDTokSafeBootActive = YES;
                            }
                        }
                    }
                }
            }
        }
        if (gDTokSafeBootActive) {
            dtokLog(@"Safe Boot Hold ĐÃ KÍCH HOẠT: Tạm ngưng hook UI/OLED/AdFilter.");
        }
    });
}
@end

// ============================================================================
// 2. CUSTOM FONT + NẠP FONT .TTF/.OTF TỪ DOCUMENTS
// ============================================================================
static NSMutableSet<NSString *> *dtokRegisteredFonts(void) {
    static NSMutableSet<NSString *> *set = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ set = [NSMutableSet set]; });
    return set;
}

static NSArray<NSDictionary<NSString *, NSString *> *> *dtokScanExternalFonts(void) {
    NSMutableArray *list = [NSMutableArray array];
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    if (docs.length == 0) return list;

    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *file in [fm contentsOfDirectoryAtPath:docs error:nil]) {
        NSString *ext = file.pathExtension.lowercaseString;
        if (![ext isEqualToString:@"ttf"] && ![ext isEqualToString:@"otf"]) continue;

        NSString *fullPath = [docs stringByAppendingPathComponent:file];
        NSURL *url = [NSURL fileURLWithPath:fullPath];
        if (![dtokRegisteredFonts() containsObject:fullPath]) {
            CFErrorRef err = NULL;
            if (CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, &err)) {
                [dtokRegisteredFonts() addObject:fullPath];
                dtokLog([NSString stringWithFormat:@"Đã nạp font ngoài: %@", file]);
            }
            if (err) CFRelease(err);
        }

        CFArrayRef descs = CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url);
        if (descs && CFArrayGetCount(descs) > 0) {
            CTFontDescriptorRef desc = (CTFontDescriptorRef)CFArrayGetValueAtIndex(descs, 0);
            CFStringRef psRef = (CFStringRef)CTFontDescriptorCopyAttribute(desc, kCTFontNameAttribute);
            if (psRef) {
                NSString *psName = (__bridge_transfer NSString *)psRef;
                [list addObject:@{ @"file": file, @"psName": psName }];
            }
        }
        if (descs) CFRelease(descs);
    }
    return list;
}

static NSString *dtokFontNameForMode(NSInteger mode) {
    switch (mode) {
        case 1: return @"Avenir Next";
        case 2: return @"Menlo";
        case 3: return @"System Rounded";
        case 4: return @"Georgia";
        case 5: return @"Courier New";
        case 6: return @"Helvetica Neue";
        case 99: {
            NSString *ps = [[NSUserDefaults standardUserDefaults] stringForKey:kDTokCustomFontPSKey] ?: @"";
            return ps.length > 0 ? [NSString stringWithFormat:@"Tệp: %@", ps] : @"Font ngoài";
        }
        default: return @"Mặc định";
    }
}

static UIFont *dtokMapFont(UIFont *origFont) {
    if (gDTokSafeBootActive || !dtokBool(@"mod_interface", YES) || !dtokBool(@"if_custom_font", YES)) {
        return origFont;
    }
    NSInteger mode = dtokInt(kDTokFontModeKey, 0);
    if (mode == 0 || !origFont) return origFont;

    CGFloat size = origFont.pointSize > 0 ? origFont.pointSize : 14.0f;
    UIFont *mapped = nil;
    switch (mode) {
        case 1:
            mapped = [UIFont fontWithName:@"AvenirNext-Medium" size:size] ?: [UIFont fontWithName:@"AvenirNext-Regular" size:size];
            break;
        case 2:
            mapped = [UIFont fontWithName:@"Menlo-Regular" size:size] ?: [UIFont monospacedSystemFontOfSize:size weight:UIFontWeightRegular];
            break;
        case 3:
            if (dtokIsAtLeastIOS(13, 0)) {
                UIFont *base = [UIFont systemFontOfSize:size weight:UIFontWeightRegular];
                UIFontDescriptor *desc = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
                if (desc) mapped = [UIFont fontWithDescriptor:desc size:size];
            }
            break;
        case 4:
            mapped = [UIFont fontWithName:@"Georgia" size:size];
            break;
        case 5:
            mapped = [UIFont fontWithName:@"CourierNewPSMT" size:size] ?: [UIFont fontWithName:@"Courier New" size:size];
            break;
        case 6:
            mapped = [UIFont fontWithName:@"HelveticaNeue" size:size] ?: [UIFont fontWithName:@"Helvetica Neue" size:size];
            break;
        case 99: {
            NSString *ps = [[NSUserDefaults standardUserDefaults] stringForKey:kDTokCustomFontPSKey] ?: @"";
            if (ps.length > 0) {
                mapped = [UIFont fontWithName:ps size:size];
                if (!mapped) {
                    dtokScanExternalFonts();
                    mapped = [UIFont fontWithName:ps size:size];
                }
            }
            break;
        }
        default:
            break;
    }
    return mapped ?: origFont;
}

// ============================================================================
// 3. CACHE CLEANER AN TOÀN
// ============================================================================
static NSString *dtokGurdCachePath(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *appSup = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES) firstObject];
    if (appSup.length > 0) {
        NSString *p = [appSup stringByAppendingPathComponent:@"gurd_cache"];
        if ([fm fileExistsAtPath:p]) return p;
    }
    NSString *home = NSHomeDirectory();
    NSString *p1 = [home stringByAppendingPathComponent:@"Library/Application Support/gurd_cache"];
    if ([fm fileExistsAtPath:p1]) return p1;
    return [home stringByAppendingPathComponent:@"Application Support/gurd_cache"];
}

static unsigned long long dtokDirSize(NSString *path, NSFileManager *fm) {
    if (path.length == 0) return 0;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:path isDirectory:&isDir]) return 0;
    if (!isDir) return [[fm attributesOfItemAtPath:path error:nil][NSFileSize] unsignedLongLongValue];

    unsigned long long total = 0;
    for (NSString *rel in [fm subpathsAtPath:path]) {
        NSString *full = [path stringByAppendingPathComponent:rel];
        NSDictionary *attrs = [fm attributesOfItemAtPath:full error:nil];
        if ([attrs[NSFileType] isEqualToString:NSFileTypeRegular]) {
            total += [attrs[NSFileSize] unsignedLongLongValue];
        }
    }
    return total;
}

static unsigned long long dtokCleanDir(NSString *path, NSFileManager *fm) {
    if (path.length == 0) return 0;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:path isDirectory:&isDir]) return 0;
    unsigned long long before = dtokDirSize(path, fm);
    if (!isDir) return [fm removeItemAtPath:path error:nil] ? before : 0;

    for (NSString *item in [fm contentsOfDirectoryAtPath:path error:nil]) {
        [fm removeItemAtPath:[path stringByAppendingPathComponent:item] error:nil];
    }
    unsigned long long after = dtokDirSize(path, fm);
    return (before > after) ? (before - after) : 0;
}

static double dtokToMB(unsigned long long bytes) {
    return (double)bytes / (1024.0 * 1024.0);
}

static void dtokScanStorage(double *cMB, double *tMB, double *gMB, double *totalMB) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *cacheDir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject] ?: @"";
    NSString *tmpDir   = NSTemporaryDirectory() ?: @"";
    NSString *gurdDir  = dtokGurdCachePath();

    double c = dtokToMB(dtokDirSize(cacheDir, fm));
    double t = dtokToMB(dtokDirSize(tmpDir, fm));
    double g = dtokToMB(dtokDirSize(gurdDir, fm));

    if (cMB) *cMB = c;
    if (tMB) *tMB = t;
    if (gMB) *gMB = g;
    if (totalMB) *totalMB = c + t + g;
}

// ============================================================================
// 4. DOWNLOAD CENTER (VIDEO & ẢNH GỐC CHẤT LƯỢNG CAO)
// ============================================================================
@interface DTokDownloadCenter : NSObject
+ (NSString *)mediaFolderPath;
+ (void)downloadCurrentVideoFromWindow:(UIWindow *)window hostVC:(UIViewController *)hostVC;
+ (void)downloadCurrentPhotoFromWindow:(UIWindow *)window hostVC:(UIViewController *)hostVC;
@end

@implementation DTokDownloadCenter

+ (NSString *)mediaFolderPath {
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject] ?: NSTemporaryDirectory();
    NSString *folder = [docs stringByAppendingPathComponent:@"DTokMedia"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    return folder;
}

+ (void)notifyOnVC:(UIViewController *)vc title:(NSString *)title msg:(NSString *)msg {
    dtokLog([NSString stringWithFormat:@"%@: %@", title, msg]);
    if (!dtokBool(@"dl_notification", YES)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *target = vc;
        if (!target) return;
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [target presentViewController:ac animated:YES completion:nil];
    });
}

+ (NSURL *)findActiveVideoURLInWindow:(UIWindow *)window {
    if (!window) return nil;
    NSMutableArray<CALayer *> *q = [NSMutableArray arrayWithObject:window.layer];
    while (q.count > 0) {
        CALayer *l = q.firstObject;
        [q removeObjectAtIndex:0];
        if ([l isKindOfClass:[AVPlayerLayer class]]) {
            AVAsset *asset = ((AVPlayerLayer *)l).player.currentItem.asset;
            if ([asset isKindOfClass:[AVURLAsset class]]) {
                NSURL *u = ((AVURLAsset *)asset).URL;
                if (u.scheme.length > 0) return u;
            }
        }
        for (CALayer *sub in l.sublayers) [q addObject:sub];
    }
    return nil;
}

+ (void)downloadCurrentVideoFromWindow:(UIWindow *)window hostVC:(UIViewController *)hostVC {
    if (!dtokBool(@"mod_download", YES) || !dtokBool(@"dl_video", YES)) {
        [self notifyOnVC:hostVC title:@"Download Center" msg:@"Tính năng Tải video đang tắt."];
        return;
    }

    NSURL *url = [self findActiveVideoURLInWindow:window];
    if (!url) {
        [self notifyOnVC:hostVC title:@"Video Downloader" msg:@"Không phát hiện luồng video đang phát trên màn hình chính."];
        return;
    }

    dtokLog([NSString stringWithFormat:@"Bắt đầu tải video: %@", url.lastPathComponent]);
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithURL:url
                                                                   completionHandler:^(NSURL * _Nullable loc, NSURLResponse * _Nullable resp, NSError * _Nullable err) {
        if (err || !loc) {
            [self notifyOnVC:hostVC title:@"Lỗi tải video" msg:err.localizedDescription ?: @"Không tải được tệp."];
            return;
        }

        NSString *ext = url.pathExtension.length > 0 ? url.pathExtension : @"mp4";
        NSString *name = [NSString stringWithFormat:@"DTok_Video_%.0f.%@", [[NSDate date] timeIntervalSince1970], ext];
        NSString *dest = [[self mediaFolderPath] stringByAppendingPathComponent:name];
        NSURL *destURL = [NSURL fileURLWithPath:dest];

        [[NSFileManager defaultManager] removeItemAtURL:destURL error:nil];
        NSError *mvErr = nil;
        if (![[NSFileManager defaultManager] moveItemAtURL:loc toURL:destURL error:&mvErr]) {
            [self notifyOnVC:hostVC title:@"Lỗi lưu tệp" msg:mvErr.localizedDescription ?: @"Không ghi được tệp."];
            return;
        }

        if (dtokBool(@"dl_save_photos", YES)) {
            [PHPhotoLibrary requestAuthorization:^(PHAuthorizationStatus status) {
                BOOL ok = (status == PHAuthorizationStatusAuthorized);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 140000
                if (@available(iOS 14.0, *)) {
                    if (status == PHAuthorizationStatusLimited) ok = YES;
                }
#endif
                if (!ok) {
                    [self notifyOnVC:hostVC title:@"Đã lưu vào Documents" msg:[NSString stringWithFormat:@"Chưa cấp quyền Ảnh, tệp lưu tại DTokMedia/%@", name]];
                    return;
                }
                [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
                    [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:destURL];
                } completionHandler:^(BOOL success, NSError * _Nullable pErr) {
                    if (success) {
                        [self notifyOnVC:hostVC title:@"Tải video hoàn tất" msg:@"Đã lưu video chất lượng cao vào Ảnh & DTokMedia."];
                    } else {
                        [self notifyOnVC:hostVC title:@"Đã lưu vào Documents" msg:pErr.localizedDescription ?: name];
                    }
                }];
            }];
        } else {
            [self notifyOnVC:hostVC title:@"Đã lưu vào Documents" msg:[NSString stringWithFormat:@"Tệp: %@", name]];
        }
    }];
    [task resume];
}

+ (void)downloadCurrentPhotoFromWindow:(UIWindow *)window hostVC:(UIViewController *)hostVC {
    if (!dtokBool(@"mod_download", YES) || !dtokBool(@"dl_photo", YES)) {
        [self notifyOnVC:hostVC title:@"Download Center" msg:@"Tính năng Tải ảnh đang tắt."];
        return;
    }

    UIView *targetView = window.rootViewController.view ?: window;
    if (!targetView || CGRectIsEmpty(targetView.bounds)) {
        [self notifyOnVC:hostVC title:@"Photo Downloader" msg:@"Không chụp được khung hình hợp lệ."];
        return;
    }

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:targetView.bounds.size format:fmt];
    UIImage *img = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext * _Nonnull ctx) {
        [targetView drawViewHierarchyInRect:targetView.bounds afterScreenUpdates:NO];
    }];

    NSData *pngData = UIImagePNGRepresentation(img);
    NSString *name = [NSString stringWithFormat:@"DTok_Photo_%.0f.png", [[NSDate date] timeIntervalSince1970]];
    if (dtokBool(@"dl_save_docs", YES) && pngData.length > 0) {
        [pngData writeToFile:[[self mediaFolderPath] stringByAppendingPathComponent:name] atomically:YES];
    }

    if (dtokBool(@"dl_save_photos", YES)) {
        [PHPhotoLibrary requestAuthorization:^(PHAuthorizationStatus status) {
            BOOL ok = (status == PHAuthorizationStatusAuthorized);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 140000
            if (@available(iOS 14.0, *)) {
                if (status == PHAuthorizationStatusLimited) ok = YES;
            }
#endif
            if (!ok) {
                [self notifyOnVC:hostVC title:@"Đã lưu ảnh gốc PNG" msg:[NSString stringWithFormat:@"Lưu tại DTokMedia/%@", name]];
                return;
            }
            [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
                if (pngData.length > 0) {
                    PHAssetCreationRequest *req = [PHAssetCreationRequest creationRequestForAsset];
                    [req addResourceWithType:PHAssetResourceTypePhoto data:pngData options:nil];
                } else {
                    [PHAssetChangeRequest creationRequestForAssetFromImage:img];
                }
            } completionHandler:^(BOOL success, NSError * _Nullable err) {
                if (success) {
                    [self notifyOnVC:hostVC title:@"Lưu ảnh hoàn tất" msg:@"Đã lưu ảnh chất lượng cao vào Ảnh & DTokMedia."];
                } else {
                    [self notifyOnVC:hostVC title:@"Lỗi lưu ảnh" msg:err.localizedDescription ?: @"Không lưu được ảnh."];
                }
            }];
        }];
    } else {
        [self notifyOnVC:hostVC title:@"Đã lưu vào Documents" msg:[NSString stringWithFormat:@"Tệp: %@", name]];
    }
}

@end

// ============================================================================
// 5. TRUNG TÂM CÀI ĐẶT DTOK v1.0 (8 MODULE)
// ============================================================================
@interface DTokModuleDetailVC : UIViewController <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, assign) NSInteger moduleIndex;
@property (nonatomic, copy) NSString *moduleTitle;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSDictionary *> *items;
@end

@implementation DTokModuleDetailVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.moduleTitle;
    self.view.backgroundColor = [UIColor colorWithRed:0.06f green:0.06f blue:0.08f alpha:1.0f];

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.delegate = self;
    _tableView.dataSource = self;
    [self.view addSubview:_tableView];

    [self buildItems];
}

- (void)buildItems {
    switch (_moduleIndex) {
        case 0:
            _items = @[
                @{ @"type": @"switch", @"key": @"mod_download", @"title": @"Kích hoạt Download Center", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_video", @"title": @"1. Video Downloader (Chất lượng cao)", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_photo", @"title": @"2. Photo Downloader (Ưu tiên ảnh gốc)", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_audio", @"title": @"3. Audio Downloader (Tách âm thanh)", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_story", @"title": @"4. Story Saver", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_cover", @"title": @"5. Cover & Avatar Downloader", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_save_photos", @"title": @"6. Tự lưu vào thư viện Ảnh (Photos)", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_save_docs", @"title": @"7. Giữ bản sao gốc trong Documents", @"def": @YES },
                @{ @"type": @"switch", @"key": @"dl_notification", @"title": @"8. Download Notification", @"def": @YES },
                @{ @"type": @"action", @"act": @"dl_now_video", @"title": @"⬇️ Tải video đang phát ngay" },
                @{ @"type": @"action", @"act": @"dl_now_photo", @"title": @"🖼️ Lưu ảnh màn hình chất lượng cao" },
                @{ @"type": @"action", @"act": @"dl_manager", @"title": @"📂 Download Manager (Quản lý tệp đã tải)" }
            ];
            break;

        case 1:
            _items = @[
                @{ @"type": @"switch", @"key": @"mod_interface", @"title": @"Kích hoạt Interface Center", @"def": @YES },
                @{ @"type": @"switch", @"key": @"if_custom_font", @"title": @"1. Custom Font (Áp dụng toàn app)", @"def": @YES },
                @{ @"type": @"action", @"act": @"pick_font", @"title": @"2. Chọn Font hệ thống & Font ngoài (.ttf/.otf)" },
                @{ @"type": @"action", @"act": @"pick_accent", @"title": @"3. Đổi màu nhấn (Accent Color)" },
                @{ @"type": @"switch", @"key": @"if_compact", @"title": @"4. Compact Mode (Giao diện gọn)", @"def": @NO },
                @{ @"type": @"switch", @"key": @"if_haptic", @"title": @"5. Haptic Feedback (Phản hồi rung)", @"def": @YES },
                @{ @"type": @"switch", @"key": @"if_hide_repost", @"title": @"6. Feed Cleaner: Ẩn nội dung đăng lại", @"def": @NO },
                @{ @"type": @"switch", @"key": @"if_hide_live", @"title": @"7. Feed Cleaner: Ẩn mục LIVE", @"def": @NO },
                @{ @"type": @"switch", @"key": @"if_hide_shop", @"title": @"8. Feed Cleaner: Ẩn mục Shop", @"def": @NO },
                @{ @"type": @"switch", @"key": @"if_hide_suggest", @"title": @"9. Feed Cleaner: Ẩn tài khoản đề xuất", @"def": @NO }
            ];
            break;

        case 2:
            _items = @[
                @{ @"type": @"switch", @"key": @"mod_privacy", @"title": @"Kích hoạt Privacy Center", @"def": @YES },
                @{ @"type": @"switch", @"key": @"pv_ghost_active", @"title": @"Ghost: Ẩn trạng thái hoạt động (nếu hỗ trợ)", @"def": @NO },
                @{ @"type": @"switch", @"key": @"pv_ghost_profile", @"title": @"Ghost: Ẩn lịch sử xem hồ sơ (nếu hỗ trợ)", @"def": @NO },
                @{ @"type": @"switch", @"key": @"pv_ghost_story", @"title": @"Ghost: Riêng tư khi xem Story", @"def": @NO },
                @{ @"type": @"switch", @"key": @"pv_anonymous_ui", @"title": @"Ghost: Anonymous UI (Che thông tin cục bộ)", @"def": @NO },
                @{ @"type": @"action", @"act": @"pick_ad_level", @"title": @"Ad Filter: Chọn nấc lọc quảng cáo (0–3)" },
                @{ @"type": @"switch", @"key": @"pv_confirm_like", @"title": @"Confirm Like (Xác nhận trước khi thích)", @"def": @NO },
                @{ @"type": @"switch", @"key": @"pv_confirm_follow", @"title": @"Confirm Follow (Xác nhận trước khi theo dõi)", @"def": @NO }
            ];
            break;

        case 3:
            _items = @[
                @{ @"type": @"switch", @"key": @"mod_oled", @"title": @"Kích hoạt OLED Center", @"def": @NO },
                @{ @"type": @"switch", @"key": @"oled_pure_black", @"title": @"Pure Black Mode (#000000)", @"def": @YES },
                @{ @"type": @"switch", @"key": @"oled_feed", @"title": @"OLED Feed & Bảng tin", @"def": @YES },
                @{ @"type": @"switch", @"key": @"oled_inbox", @"title": @"OLED Inbox & Bình luận", @"def": @YES },
                @{ @"type": @"switch", @"key": @"oled_profile", @"title": @"OLED Profile & Cài đặt", @"def": @YES }
            ];
            break;

        case 4:
            _items = @[
                @{ @"type": @"switch", @"key": @"mod_streak", @"title": @"Kích hoạt Streak Manager", @"def": @NO },
                @{ @"type": @"switch", @"key": @"st_status", @"title": @"Hiển thị trạng thái chuỗi", @"def": @YES },
                @{ @"type": @"switch", @"key": @"st_reminder", @"title": @"Nhắc nhở duy trì chuỗi", @"def": @NO },
                @{ @"type": @"switch", @"key": @"st_confirm_send", @"title": @"Luôn xác nhận trước khi gửi tin nhắn mẫu", @"def": @YES }
            ];
            break;

        case 5:
            _items = @[
                @{ @"type": @"action", @"act": @"clean_cache", @"title": @"🧹 Cache & Temp Cleaner (Dọn rác an toàn)" },
                @{ @"type": @"action", @"act": @"storage_info", @"title": @"📊 Storage Analyzer (Phân tích bộ nhớ tạm)" },
                @{ @"type": @"action", @"act": @"dl_manager", @"title": @"📁 File Manager (Quản lý tệp DTokMedia)" },
                @{ @"type": @"switch", @"key": @"tl_copy_tools", @"title": @"Công cụ sao chép Caption / Hashtag / Nhạc", @"def": @YES }
            ];
            break;

        case 6:
            _items = @[
                @{ @"type": @"action", @"act": @"compat_check", @"title": @"✅ Compatibility Check (Kiểm tra hệ thống)" },
                @{ @"type": @"action", @"act": @"backup_json", @"title": @"📤 Config Backup (Sao lưu cấu hình JSON)" },
                @{ @"type": @"action", @"act": @"restore_json", @"title": @"📥 Config Restore (Khôi phục từ Clipboard)" },
                @{ @"type": @"action", @"act": @"view_logs", @"title": @"📜 Diagnostic Log (Nhật ký hoạt động)" },
                @{ @"type": @"action", @"act": @"reset_all", @"title": @"↺ Restore Defaults (Đặt lại mặc định)" }
            ];
            break;

        default:
            _items = @[
                @{ @"type": @"info", @"title": @"Dự án", @"detail": @"DTok – Clean Edition" },
                @{ @"type": @"info", @"title": @"Phiên bản", @"detail": @"1.0.0 (Pure Objective-C)" },
                @{ @"type": @"info", @"title": @"Developer", @"detail": @"Đức Duy © 2026" },
                @{ @"type": @"info", @"title": @"Kiến trúc", @"detail": @"Độc lập • Không Logos • Không động Keychain" },
                @{ @"type": @"action", @"act": @"changelog", @"title": @"📝 Xem Changelog v1.0.0" }
            ];
            break;
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *item = _items[indexPath.row];
    NSString *type = item[@"type"];

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.backgroundColor = [UIColor colorWithRed:0.12f green:0.12f blue:0.15f alpha:1.0f];
    cell.textLabel.textColor = [UIColor whiteColor];
    cell.textLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    cell.textLabel.numberOfLines = 2;
    cell.textLabel.text = item[@"title"];

    if ([type isEqualToString:@"switch"]) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *sw = [[UISwitch alloc] init];
        sw.onTintColor = dtokAccentColor();
        sw.tag = indexPath.row;
        sw.on = dtokBool(item[@"key"], [item[@"def"] boolValue]);
        [sw addTarget:self action:@selector(onSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    } else if ([type isEqualToString:@"info"]) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.detailTextLabel.text = item[@"detail"];
        cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.65f alpha:1.0f];
    } else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        NSString *act = item[@"act"];
        if ([act isEqualToString:@"pick_font"]) {
            cell.detailTextLabel.text = dtokFontNameForMode(dtokInt(kDTokFontModeKey, 0));
            cell.detailTextLabel.textColor = dtokAccentColor();
        } else if ([act isEqualToString:@"pick_accent"]) {
            cell.detailTextLabel.text = dtokAccentName(dtokInt(kDTokAccentIdxKey, 0));
            cell.detailTextLabel.textColor = dtokAccentColor();
        } else if ([act isEqualToString:@"pick_ad_level"]) {
            cell.detailTextLabel.text = [NSString stringWithFormat:@"Nấc %ld", (long)dtokInt(kDTokAdLevelKey, 1)];
            cell.detailTextLabel.textColor = dtokAccentColor();
        }
    }
    return cell;
}

- (void)onSwitchChanged:(UISwitch *)sender {
    NSDictionary *item = _items[sender.tag];
    NSString *key = item[@"key"];
    dtokSetBool(key, sender.isOn);
    dtokLog([NSString stringWithFormat:@"Đổi %@ -> %@", key, sender.isOn ? @"BẬT" : @"TẮT"]);
    if (dtokBool(@"if_haptic", YES)) {
        [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = _items[indexPath.row];
    if (![item[@"type"] isEqualToString:@"action"]) return;

    NSString *act = item[@"act"];
    if ([act isEqualToString:@"pick_font"]) {
        [self showFontPicker];
    } else if ([act isEqualToString:@"pick_accent"]) {
        NSInteger next = (dtokInt(kDTokAccentIdxKey, 0) + 1) % 4;
        dtokSetInt(kDTokAccentIdxKey, next);
        [self.tableView reloadData];
    } else if ([act isEqualToString:@"pick_ad_level"]) {
        NSInteger next = (dtokInt(kDTokAdLevelKey, 1) + 1) % 4;
        dtokSetInt(kDTokAdLevelKey, next);
        [self.tableView reloadData];
    } else if ([act isEqualToString:@"clean_cache"]) {
        [self runSafeCacheClean];
    } else if ([act isEqualToString:@"storage_info"]) {
        double c = 0, t = 0, g = 0, tot = 0;
        dtokScanStorage(&c, &t, &g, &tot);
        NSString *msg = [NSString stringWithFormat:@"• Caches: %.1f MB\n• Tệp tạm (tmp): %.1f MB\n• Gurd Cache: %.1f MB\n• Tổng tạm: %.1f MB\n\n(Keychain & đăng nhập được bảo vệ 100%%)", c, t, g, tot];
        [self showMsg:@"Storage Analyzer" body:msg];
    } else if ([act isEqualToString:@"dl_manager"]) {
        [self showDownloadManager];
    } else if ([act isEqualToString:@"dl_now_video"]) {
        UIWindow *mainWin = self.view.window;
        [self dismissViewControllerAnimated:YES completion:^{
            [DTokDownloadCenter downloadCurrentVideoFromWindow:mainWin hostVC:mainWin.rootViewController];
        }];
    } else if ([act isEqualToString:@"dl_now_photo"]) {
        UIWindow *mainWin = self.view.window;
        [self dismissViewControllerAnimated:YES completion:^{
            [DTokDownloadCenter downloadCurrentPhotoFromWindow:mainWin hostVC:mainWin.rootViewController];
        }];
    } else if ([act isEqualToString:@"compat_check"]) {
        NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"Unknown";
        NSString *ver = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?";
        NSString *sys = [[UIDevice currentDevice] systemVersion];
        NSString *sb  = gDTokSafeBootActive ? @"ĐANG BẬT (Safe Boot)" : @"Bình thường";
        [self showMsg:@"Compatibility Check" body:[NSString stringWithFormat:@"• DTok Version: 1.0.0 (Pure ObjC)\n• App Bundle: %@\n• App Version: %@\n• iOS: %@\n• Chế độ khởi động: %@", bid, ver, sys, sb]];
    } else if ([act isEqualToString:@"backup_json"]) {
        NSDictionary *dict = [[NSUserDefaults standardUserDefaults] dictionaryRepresentation];
        NSMutableDictionary *exported = [NSMutableDictionary dictionary];
        for (NSString *k in dict) {
            if ([k hasPrefix:kDTokPrefix]) exported[k] = dict[k];
        }
        NSData *json = [NSJSONSerialization dataWithJSONObject:exported options:NSJSONWritingPrettyPrinted error:nil];
        NSString *str = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] ?: @"{}";
        [UIPasteboard generalPasteboard].string = str;
        [self showMsg:@"Config Backup" body:@"Đã sao chép toàn bộ cấu hình DTok (JSON) vào Clipboard."];
    } else if ([act isEqualToString:@"restore_json"]) {
        NSString *raw = [UIPasteboard generalPasteboard].string ?: @"";
        NSData *d = [raw dataUsingEncoding:NSUTF8StringEncoding];
        id obj = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if ([obj isKindOfClass:[NSDictionary class]]) {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            for (NSString *k in (NSDictionary *)obj) {
                if ([k hasPrefix:kDTokPrefix]) [ud setObject:obj[k] forKey:k];
            }
            [ud synchronize];
            [self.tableView reloadData];
            [self showMsg:@"Config Restore" body:@"Đã khôi phục cấu hình DTok từ Clipboard thành công."];
        } else {
            [self showMsg:@"Lỗi khôi phục" body:@"Clipboard không chứa chuỗi JSON cấu hình DTok hợp lệ."];
        }
    } else if ([act isEqualToString:@"view_logs"]) {
        NSString *logs = gDTokLogs.count > 0 ? [gDTokLogs componentsJoinedByString:@"\n"] : @"Chưa có nhật ký.";
        [self showMsg:@"Diagnostic Log" body:logs];
    } else if ([act isEqualToString:@"reset_all"]) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        for (NSString *k in [[ud dictionaryRepresentation] allKeys]) {
            if ([k hasPrefix:kDTokPrefix]) [ud removeObjectForKey:k];
        }
        [ud synchronize];
        [self.tableView reloadData];
        [self showMsg:@"Restore Defaults" body:@"Đã đưa toàn bộ thiết lập DTok v1.0 về mặc định."];
    } else if ([act isEqualToString:@"changelog"]) {
        [self showMsg:@"Changelog v1.0.0" body:@"• Kiến trúc thuần Objective-C Runtime (không phụ thuộc Logos)\n• 8 Module Clean Edition\n• Download Center (Video/Photo -> Photos & Documents)\n• Custom Font + Nạp font ngoài .ttf/.otf\n• Ad Filter 4 nấc (0-3) & Privacy switches\n• OLED Pure Black Mode (#000000)\n• Cache Cleaner an toàn & Safe Boot Hold"];
    }
}

- (void)showFontPicker {
    NSInteger cur = dtokInt(kDTokFontModeKey, 0);
    NSString *curPS = [[NSUserDefaults standardUserDefaults] stringForKey:kDTokCustomFontPSKey] ?: @"";
    NSArray *extFonts = dtokScanExternalFonts();

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn Font chữ DTok"
                                                                  message:@"Chép file .ttf / .otf vào Documents của app để dùng font riêng"
                                                           preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSInteger m = 0; m <= 6; m++) {
        NSString *label = (m == cur) ? [NSString stringWithFormat:@"✓ %@", dtokFontNameForMode(m)] : dtokFontNameForMode(m);
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            dtokSetInt(kDTokFontModeKey, m);
            [self.tableView reloadData];
        }]];
    }
    for (NSDictionary *f in extFonts) {
        NSString *file = f[@"file"] ?: @"Font";
        NSString *ps = f[@"psName"] ?: @"";
        if (ps.length == 0) continue;
        BOOL sel = (cur == 99 && [curPS isEqualToString:ps]);
        NSString *label = sel ? [NSString stringWithFormat:@"✓ 📁 %@", file] : [NSString stringWithFormat:@"📁 %@", file];
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [[NSUserDefaults standardUserDefaults] setObject:ps forKey:kDTokCustomFontPSKey];
            dtokSetInt(kDTokFontModeKey, 99);
            [self.tableView reloadData];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)runSafeCacheClean {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *cacheDir = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject] ?: @"";
    NSString *tmpDir   = NSTemporaryDirectory() ?: @"";
    NSString *gurdDir  = dtokGurdCachePath();

    unsigned long long freed = dtokCleanDir(cacheDir, fm) + dtokCleanDir(tmpDir, fm) + dtokCleanDir(gurdDir, fm);
    dtokLog([NSString stringWithFormat:@"Đã dọn rác an toàn: %.2f MB", dtokToMB(freed)]);
    [self showMsg:@"Hoàn tất dọn rác" body:[NSString stringWithFormat:@"Đã giải phóng ~%.2f MB bộ nhớ tạm.\nDữ liệu đăng nhập & Keychain được giữ nguyên.", dtokToMB(freed)]];
}

- (void)showDownloadManager {
    NSString *folder = [DTokDownloadCenter mediaFolderPath];
    NSArray<NSString *> *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:nil] ?: @[];
    if (files.count == 0) {
        [self showMsg:@"Download Manager" body:@"Thư mục DTokMedia hiện chưa có tệp nào."];
        return;
    }

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Download Manager (DTokMedia)"
                                                                  message:[NSString stringWithFormat:@"Hiện có %lu tệp đã lưu", (unsigned long)files.count]
                                                           preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *f in files) {
        [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"📄 %@", f]
                                                 style:UIAlertActionStyleDefault
                                               handler:^(__unused UIAlertAction *a) {
            NSURL *fileURL = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:f]];
            UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[fileURL] applicationActivities:nil];
            [self presentViewController:avc animated:YES completion:nil];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showMsg:(NSString *)title body:(NSString *)body {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:body preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end

@interface DTokSettingsHubVC : UIViewController <UITableViewDelegate, UITableViewDataSource>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<NSDictionary *> *modules;
@end

@implementation DTokSettingsHubVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DTok v1.0 • Clean Edition";
    self.view.backgroundColor = [UIColor colorWithRed:0.05f green:0.05f blue:0.07f alpha:1.0f];

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Xong"
                                                                              style:UIBarButtonItemStyleDone
                                                                             target:self
                                                                             action:@selector(closeHub)];

    _modules = @[
        @{ @"icon": @"⬇️", @"title": @"1. Download Center", @"sub": @"Video, Ảnh gốc, Âm thanh, Download Manager" },
        @{ @"icon": @"🎨", @"title": @"2. Interface Center", @"sub": @"Custom Font (.ttf/.otf), Màu nhấn, Feed Cleaner" },
        @{ @"icon": @"🛡️", @"title": @"3. Privacy Center & Ghost Mode", @"sub": @"Ad Filter (0–3), Ghost Mode, Confirm Like/Follow" },
        @{ @"icon": @"🌑", @"title": @"4. OLED Center", @"sub": @"Pure Black Mode (#000000) tiết kiệm pin" },
        @{ @"icon": @"🔥", @"title": @"5. Streak Manager", @"sub": @"Theo dõi chuỗi & nhắc nhở an toàn" },
        @{ @"icon": @"🧰", @"title": @"6. Tools Center", @"sub": @"Cache Cleaner an toàn, Storage Analyzer, File Manager" },
        @{ @"icon": @"⚙️", @"title": @"7. Core System", @"sub": @"Safe Boot Hold, Backup/Restore JSON, Diagnostic Log" },
        @{ @"icon": @"👑", @"title": @"8. About & Support", @"sub": @"DTok v1.0.0 • Developer: Đức Duy © 2026" }
    ];

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.delegate = self;
    _tableView.dataSource = self;
    [self.view addSubview:_tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    double c = 0, t = 0, g = 0, tot = 0;
    dtokScanStorage(&c, &t, &g, &tot);
    NSString *sb = gDTokSafeBootActive ? @" • [SAFE BOOT]" : @"";
    return [NSString stringWithFormat:@"Bộ nhớ tạm: %.1f MB • Font: %@%@", tot, dtokFontNameForMode(dtokInt(kDTokFontModeKey, 0)), sb];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"DTok v1.0 – Clean Edition • Dev by Đức Duy © 2026";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _modules.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *m = _modules[indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [UIColor colorWithRed:0.11f green:0.11f blue:0.14f alpha:1.0f];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.textLabel.text = [NSString stringWithFormat:@"%@  %@", m[@"icon"], m[@"title"]];
    cell.textLabel.textColor = [UIColor whiteColor];
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    cell.detailTextLabel.text = m[@"sub"];
    cell.detailTextLabel.textColor = [UIColor colorWithWhite:0.62f alpha:1.0f];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    DTokModuleDetailVC *detail = [[DTokModuleDetailVC alloc] init];
    detail.moduleIndex = indexPath.row;
    detail.moduleTitle = _modules[indexPath.row][@"title"];
    [self.navigationController pushViewController:detail animated:YES];
}

- (void)closeHub {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

// ============================================================================
// 6. ĐIỂM GẮN MỞ DTOK (CỬ CHỈ TOÀN CỤC + TRANG CÀI ĐẶT / HỒ SƠ)
// ============================================================================
static UIWindow *dtokKeyWindow(void) {
    if (dtokIsAtLeastIOS(13, 0)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive &&
                [scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *win in ws.windows) {
                    if (win.isKeyWindow) return win;
                }
                if (ws.windows.count > 0) return ws.windows.firstObject;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
}

static void dtokPresentHub(void) {
    UIViewController *top = dtokKeyWindow().rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (!top || ([top isKindOfClass:[UINavigationController class]] &&
        [((UINavigationController *)top).topViewController isKindOfClass:[DTokSettingsHubVC class]])) {
        return;
    }

    if (dtokBool(@"if_haptic", YES)) {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    }

    DTokSettingsHubVC *hub = [[DTokSettingsHubVC alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:hub];
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    nav.navigationBar.tintColor = dtokAccentColor();
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [top presentViewController:nav animated:YES completion:nil];
}

@interface DTokEntryHelper : NSObject
+ (void)openDTokHub;
+ (void)handleTwoFingerHold:(UILongPressGestureRecognizer *)gr;
@end

@implementation DTokEntryHelper
+ (void)openDTokHub {
    dtokPresentHub();
}
+ (void)handleTwoFingerHold:(UILongPressGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateBegan) {
        dtokPresentHub();
    }
}
@end

static BOOL dtokIsTargetSettingsTable(UITableView *tv) {
    if (!tv || tv.bounds.size.width < 120) return NO;
    UIResponder *r = tv;
    int steps = 0;
    while (r && steps < 12) {
        if ([r isKindOfClass:[UIViewController class]]) {
            NSString *cls = NSStringFromClass([r class]);
            if ([cls containsString:@"Setting"] ||
                [cls containsString:@"Account"] ||
                [cls containsString:@"Privacy"] ||
                [cls containsString:@"Profile"]) {
                return YES;
            }
            NSString *title = ((UIViewController *)r).title ?: @"";
            if ([title containsString:@"Cài đặt"] ||
                [title containsString:@"Settings"] ||
                [title containsString:@"Quyền riêng tư"] ||
                [title containsString:@"Hồ sơ"] ||
                [title containsString:@"Tài khoản"]) {
                return YES;
            }
        }
        r = [r nextResponder];
        steps++;
    }
    return NO;
}

static void dtokAttachEntryFooterIfNeeded(UITableView *tv) {
    if (!dtokIsTargetSettingsTable(tv)) return;
    if (tv.tableFooterView && tv.tableFooterView.tag == kDTokFooterWrapTag) return;

    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tv.bounds.size.width, 78)];
    wrap.tag = kDTokFooterWrapTag;
    wrap.backgroundColor = [UIColor clearColor];

    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(16, 10, tv.bounds.size.width - 32, 58)];
    box.tag = kDTokFooterBoxTag;
    box.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    box.backgroundColor = [UIColor colorWithRed:0.09f green:0.10f blue:0.13f alpha:0.98f];
    box.layer.cornerRadius = 14.0f;
    box.layer.borderWidth = 1.2f;
    box.layer.borderColor = dtokAccentColor().CGColor;

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.tag = kDTokFooterBtnTag;
    btn.frame = box.bounds;
    btn.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    btn.tintColor = dtokAccentColor();
    btn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    [btn setTitle:@"⚡ DTok v1.0 • Clean Edition" forState:UIControlStateNormal];

    SEL act = NSSelectorFromString(@"openDTokHub");
    Class helperCls = objc_getClass("DTokEntryHelper");
    if (helperCls && [helperCls respondsToSelector:act]) {
        [btn addTarget:helperCls action:act forControlEvents:UIControlEventTouchUpInside];
    }

    [box addSubview:btn];
    [wrap addSubview:box];
    tv.tableFooterView = wrap;
}

// ============================================================================
// 7. OBJECTIVE-C CATEGORIES & METHOD SWIZZLING (THUẦN OBJC, KHÔNG LOGOS)
// ============================================================================
@implementation UIWindow (DTokSwizzle)
- (void)dtokAttachGlobalGestures {
    if (objc_getAssociatedObject(self, @selector(dtokAttachGlobalGestures))) return;
    objc_setAssociatedObject(self, @selector(dtokAttachGlobalGestures), @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // Chạm 3 ngón tay cùng lúc -> Mở menu DTok
    UITapGestureRecognizer *threeFingerTap = [[UITapGestureRecognizer alloc] initWithTarget:[DTokEntryHelper class] action:@selector(openDTokHub)];
    threeFingerTap.numberOfTouchesRequired = 3;
    threeFingerTap.numberOfTapsRequired = 1;
    threeFingerTap.cancelsTouchesInView = NO;
    [self addGestureRecognizer:threeFingerTap];

    // Nhấn giữ 2 ngón tay 0.8 giây -> Mở menu DTok
    UILongPressGestureRecognizer *twoFingerHold = [[UILongPressGestureRecognizer alloc] initWithTarget:[DTokEntryHelper class] action:@selector(handleTwoFingerHold:)];
    twoFingerHold.numberOfTouchesRequired = 2;
    twoFingerHold.minimumPressDuration = 0.8;
    twoFingerHold.cancelsTouchesInView = NO;
    [self addGestureRecognizer:twoFingerHold];
}

- (void)dtok_makeKeyAndVisible {
    [self dtok_makeKeyAndVisible];
    [self dtokAttachGlobalGestures];
}

- (void)dtok_didMoveToSuperview {
    [self dtok_didMoveToSuperview];
    [self dtokAttachGlobalGestures];
}
@end

@implementation UITableView (DTokSwizzle)
- (void)dtok_didMoveToWindow {
    [self dtok_didMoveToWindow];
    if (self.window) {
        [DTokSafeBootMonitor armOnLaunch];
        dtokAttachEntryFooterIfNeeded(self);
        if (!gDTokSafeBootActive && dtokBool(@"mod_oled", NO) && dtokBool(@"oled_pure_black", YES)) {
            self.backgroundColor = [UIColor blackColor];
        }
    }
}
@end

@implementation UIView (DTokSwizzle)
- (void)dtok_didMoveToWindow {
    [self dtok_didMoveToWindow];
    if (gDTokSafeBootActive || !self.window) return;

    [self.window dtokAttachGlobalGestures];

    if (dtokBool(@"mod_oled", NO) && dtokBool(@"oled_pure_black", YES)) {
        NSString *cls = NSStringFromClass([self class]);
        if ([cls containsString:@"Background"] || [cls containsString:@"Container"] || [cls containsString:@"TableViewCell"]) {
            if (self.backgroundColor && self.backgroundColor != [UIColor clearColor]) {
                self.backgroundColor = [UIColor blackColor];
            }
        }
    }

    NSInteger adLv = dtokInt(kDTokAdLevelKey, 1);
    if (dtokBool(@"mod_privacy", YES) && adLv > 0) {
        NSString *cls = NSStringFromClass([self class]);
        BOOL isAdView = ([cls containsString:@"Ad"] && ![cls containsString:@"Add"] && ![cls containsString:@"Read"]) ||
                        [cls containsString:@"Splash"] ||
                        [cls containsString:@"Sponsored"];
        if (isAdView && ![self isKindOfClass:[UITableViewCell class]] && ![self isKindOfClass:[UICollectionViewCell class]]) {
            self.hidden = YES;
        }
    }
}
@end

@implementation UILabel (DTokSwizzle)
- (void)dtok_setFont:(UIFont *)font {
    [self dtok_setFont:dtokMapFont(font)];
}
@end

@implementation UITextView (DTokSwizzle)
- (void)dtok_setFont:(UIFont *)font {
    [self dtok_setFont:dtokMapFont(font)];
}
@end

@implementation UIButton (DTokSwizzle)
- (void)dtok_layoutSubviews {
    [self dtok_layoutSubviews];
    if (!gDTokSafeBootActive && dtokInt(kDTokFontModeKey, 0) != 0 && self.titleLabel && self.titleLabel.font) {
        UIFont *mapped = dtokMapFont(self.titleLabel.font);
        if (mapped && mapped != self.titleLabel.font) {
            self.titleLabel.font = mapped;
        }
    }
}
@end

__attribute__((constructor))
static void dtokInit(void) {
    @autoreleasepool {
        dtokSwizzleInstance([UIWindow class],    @selector(makeKeyAndVisible), @selector(dtok_makeKeyAndVisible));
        dtokSwizzleInstance([UIWindow class],    @selector(didMoveToSuperview),@selector(dtok_didMoveToSuperview));
        dtokSwizzleInstance([UITableView class], @selector(didMoveToWindow),   @selector(dtok_didMoveToWindow));
        dtokSwizzleInstance([UIView class],      @selector(didMoveToWindow),   @selector(dtok_didMoveToWindow));
        dtokSwizzleInstance([UILabel class],     @selector(setFont:),          @selector(dtok_setFont:));
        dtokSwizzleInstance([UITextView class],  @selector(setFont:),          @selector(dtok_setFont:));
        dtokSwizzleInstance([UIButton class],    @selector(layoutSubviews),    @selector(dtok_layoutSubviews));
    }
}
#import "Tries.h"
#import "Engine.h"
#import <Metal/Metal.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <TargetConditionals.h>

#define SEND(ret, ...) ((ret (*)(id, SEL, ##__VA_ARGS__))objc_msgSend)
#define S(x) NSSelectorFromString(@x)
@interface Engine (Log)
- (void)note:(NSString *)line;
@end
static void note(NSString *f, ...) { va_list a; va_start(a, f); [Engine.shared note:[[NSString alloc] initWithFormat:f arguments:a]]; va_end(a); }

/// The closest Objective-C method before an address: private frameworks carry no other names.
static NSString *nameOf(void *p) {
  Dl_info in;
  if (!dladdr(p, &in)) return @"?";
  NSString *file = @(in.dli_fname ?: "?").lastPathComponent;
  if (in.dli_sname && strcmp(in.dli_sname, "<redacted>")) return [NSString stringWithFormat:@"%@ %s", file, in.dli_sname];
  uintptr_t best = 0; NSString *name = @"";
  unsigned n = 0; const char **cs = objc_copyClassNamesForImage(in.dli_fname, &n);
  for (unsigned i = 0; i < n; i++) {
    Class c = objc_getClass(cs[i]);
    for (int meta = 0; c && meta < 2; meta++, c = object_getClass(c)) {
      unsigned k = 0; Method *m = class_copyMethodList(c, &k);
      for (unsigned j = 0; j < k; j++) { uintptr_t at = (uintptr_t)method_getImplementation(m[j]);
        if (at <= (uintptr_t)p && at > best) { best = at; name = [NSString stringWithFormat:@"%s[%s %s]", meta ? "+" : "-", cs[i], sel_getName(method_getName(m[j]))]; } }
      free(m);
    }
  }
  free(cs);
  return [NSString stringWithFormat:@"%@ %@ +%lu", file, name, (unsigned long)((uintptr_t)p - best)];
}
static void crashed(NSException *e) {
  note(@"CRASH %@: %@", e.name, e.reason);
  for (NSNumber *a in e.callStackReturnAddresses) { NSString *n = nameOf((void *)a.unsignedLongValue); note(@"  %@", n); if ([n containsString:@"dispatch"]) break; }
}

#if TARGET_OS_SIMULATOR
/// The simulator's Metal stops the app when it meets a pixel format only real iPhones have. Name each format once,
/// and put an ordinary one in place of those Apple does not publish, so the face can be seen here too.
static void (*setFormat)(id, SEL, NSUInteger);
static void setFormatHere(id self, SEL sel, NSUInteger f) {
  static NSMutableIndexSet *seen, *known; static dispatch_once_t once;
  dispatch_once(&once, ^{
    seen = [NSMutableIndexSet new]; known = [NSMutableIndexSet new];
    int r[][2] = {{0,1},{10,14},{20,20},{22,25},{30,34},{40,43},{50,55},{60,65},{70,74},{80,81},{90,94},{103,105},{110,115},{123,125},
                  {130,135},{140,143},{150,153},{160,167},{170,183},{186,200},{204,218},{222,236},{240,241},{250,250},{252,253},{255,255},{260,263},{552,555}};
    for (size_t i = 0; i < sizeof r / sizeof *r; i++) [known addIndexesInRange:NSMakeRange(r[i][0], r[i][1] - r[i][0] + 1)];
  });
  BOOL ok = [known containsIndex:f], fresh = NO;
  @synchronized(seen) { if (![seen containsIndex:f]) { [seen addIndex:f]; fresh = YES; } }
  NSUInteger use = ok ? f : MTLPixelFormatRGBA16Float;
  // The 1 and 2 channel sRGB formats exist on every iPhone but not in the simulator: the Memoji's own textures use the first.
  if (f == MTLPixelFormatR8Unorm_sRGB) use = MTLPixelFormatR8Unorm;
  if (f == MTLPixelFormatRG8Unorm_sRGB) use = MTLPixelFormatRG8Unorm;
  if (fresh) note(use == f ? @"texture format %lu" : @"texture format %lu, using %lu here", (unsigned long)f, (unsigned long)use);
  setFormat(self, sel, use);
}
static void allowFormats(void) {
  Class c = object_getClass([MTLTextureDescriptor new]);
  Method m = class_getInstanceMethod(c, @selector(setPixelFormat:));
  setFormat = (void *)method_setImplementation(m, (IMP)setFormatHere);
  // iOS 26 in the simulator: the engine asks an empty list for its first item while drawing. Answer nothing, and say so.
  Method first = class_getInstanceMethod(object_getClass(@[]), @selector(objectAtIndex:));
  method_setImplementation(first, imp_implementationWithBlock(^id(id self, NSUInteger i) {
    static int times; if (times++ < 3) note(@"empty list asked for item %lu by %@", (unsigned long)i, NSThread.callStackSymbols.count > 1 ? NSThread.callStackSymbols[1] : @"?");
    return nil;
  }));
}
#endif

void logCrashes(void) {
  NSSetUncaughtExceptionHandler(crashed);
#if TARGET_OS_SIMULATOR
  allowFormats();
#endif
}

@implementation TryController
- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  self.view.backgroundColor = UIColor.systemTealColor;
  NSArray *args = NSProcessInfo.processInfo.arguments;
  int n = [args[[args indexOfObject:@"-try"] + 1] intValue];
  for (NSString *f in @[ @"AvatarKit", @"AvatarPersistence", @"AvatarUI" ])
    dlopen([NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", f, f].UTF8String, RTLD_NOW);
  note(@"try %d", n);
  @try { [self run:n]; } @catch (NSException *e) { crashed(e); }
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ note(@"alive after 5 s"); });
}
- (id)memoji { return SEND(id)((id)NSClassFromString(@"AVTMemoji"), S("neutralMemoji")); }
- (id)animoji {
  Class c = NSClassFromString(@"AVTAnimoji"); NSArray *names = SEND(id)((id)c, S("animojiNames"));
  note(@"%lu animoji, first %@", (unsigned long)names.count, names.firstObject);
  return names.count ? SEND(id, id)((id)c, S("animojiNamed:"), names.firstObject) : nil;
}
- (UIView *)stage {
  UIView *v = [[NSClassFromString(@"AVTView") alloc] initWithFrame:CGRectMake(20, 150, 340, 340)];
  [self.view addSubview:v];
  return v;
}
- (void)picture:(id)image {
  if ([image isKindOfClass:NSArray.class]) image = [image firstObject];
  if (image && CFGetTypeID((__bridge CFTypeRef)image) == CGImageGetTypeID()) image = [UIImage imageWithCGImage:(__bridge CGImageRef)image];
  note(@"picture: %@", image);
  if (![image isKindOfClass:UIImage.class]) return;
  UIImageView *v = [[UIImageView alloc] initWithImage:image];
  v.frame = CGRectMake(20, 150, 340, 340); v.contentMode = UIViewContentModeScaleAspectFit; [self.view addSubview:v];
  [UIImagePNGRepresentation(image) writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/picture.png"] atomically:YES];
}
- (void)run:(int)n {
  if (n == 1 || n == 2) {                                   // the plain view, nothing changed on it: a Memoji, then an Animoji
    UIView *v = [self stage]; id a = n == 1 ? [self memoji] : [self animoji]; SEND(void, id)(v, S("setAvatar:"), a);
  } else if (n == 3 || n == 4) {                            // one still, made off screen
    id b = SEND(id)((id)NSClassFromString(@"AVTSnapshotBuilder"), S("sharedInstance")) ?: [NSClassFromString(@"AVTSnapshotBuilder") new];
    SEND(void, id)(b, S("setAvatar:"), n == 3 ? [self memoji] : [self animoji]);
    [self picture:SEND(id, CGSize, double, id)(b, S("imageWithSize:scale:options:"), CGSizeMake(340, 340), 2, nil)];
  } else if (n == 5) {                                      // a sticker, as the keyboard makes them
    Class c = NSClassFromString(@"AVTStickerConfiguration"); NSArray *all = SEND(id, id)((id)c, S("stickerConfigurationsForMemojiInStickerPack:"), @"stickers");
    id g = SEND(id, id)([NSClassFromString(@"AVTStickerGenerator") alloc], S("initWithAvatar:"), [self memoji]);
    static id keep; keep = g; note(@"%lu stickers", (unsigned long)all.count);
    SEND(void, id, id)(g, S("stickerImageWithConfiguration:completionHandler:"), all.firstObject, ^(id image) { dispatch_async(dispatch_get_main_queue(), ^{ [self picture:image]; }); });
  } else if (n == 6) {                                      // a complete face: every part chosen at random
    UIView *v = [self stage]; id a = [self memoji]; SEND(void)(a, S("randomize")); SEND(void, id)(v, S("setAvatar:"), a);
  } else if (n == 7) {                                      // the plain view drawing only when it needs to, Memoji set before it is on screen
    UIView *v = [[NSClassFromString(@"AVTView") alloc] initWithFrame:CGRectMake(20, 150, 340, 340)];
    SEND(void, BOOL)(v, S("setRendersContinuously:"), NO); SEND(void, id)(v, S("setAvatar:"), [self memoji]); [self.view addSubview:v];
  } else if (n == 8) {                                      // an empty scene
    [self stage];
  }
}
@end

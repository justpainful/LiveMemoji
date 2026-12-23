#import "Tries.h"
#import "Engine.h"
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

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
void logCrashes(void) { NSSetUncaughtExceptionHandler(crashed); }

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

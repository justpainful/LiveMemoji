// Looks inside the Memoji's own scene: what holds the shape, the colours and the light. Run in the simulator.
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <simd/simd.h>
#define S(x) NSSelectorFromString(@x)
#define GET(o, x) ((id (*)(id, SEL))objc_msgSend)(o, NSSelectorFromString(x))

static BOOL can(id o, NSString *s) { return o && [o respondsToSelector:NSSelectorFromString(s)]; }
static id get(id o, NSString *s) {
  if (!can(o, s)) return nil;
  @try { return [o valueForKey:s]; } @catch (NSException *e) { return nil; }
}
static void dump(Class c) {
  printf("@ %s : %s\n", class_getName(c), class_getSuperclass(c) ? class_getName(class_getSuperclass(c)) : "");
  for (int k = 0; k < 2; k++) {
    unsigned n; Method *m = class_copyMethodList(k ? c : object_getClass(c), &n);
    for (unsigned i = 0; i < n; i++) printf("  %s %s  %.90s\n", k ? "-" : "+", sel_getName(method_getName(m[i])), method_getTypeEncoding(m[i]) ?: "");
    free(m);
  }
}
static NSString *brief(id v) {
  if (!v) return @"nil";
  if ([v isKindOfClass:UIImage.class]) return [NSString stringWithFormat:@"UIImage %@", NSStringFromCGSize([v size])];
  NSString *d = [[v description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
  return [NSString stringWithFormat:@"%@ %@", NSStringFromClass([v class]), d.length > 150 ? [d substringToIndex:150] : d];
}
static int meshes = 0;
static void walk(id node, int depth) {
  NSString *pad = [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0];
  id model = get(node, @"model") ?: get(node, @"geometry"), mesh = get(model, @"mesh") ?: model;
  printf("%s- %s hidden=%s opacity=%s light=%s cam=%s\n", pad.UTF8String, [get(node, @"name") description].UTF8String ?: "", [get(node, @"hidden") ?: get(node, @"isHidden") description].UTF8String ?: "?",
         [get(node, @"opacity") description].UTF8String ?: "?", brief(get(node, @"light")).UTF8String, get(node, @"camera") ? "yes" : "no");
  if (model) {
    meshes++;
    printf("%s  model %s\n", pad.UTF8String, brief(model).UTF8String);
    NSArray *src = get(mesh, @"meshSources") ?: get(mesh, @"geometrySources") ?: get(mesh, @"sources");
    for (id s in src) printf("%s    source %s %s vectors=%s comps=%s bytes=%s stride=%s offset=%s data=%lu float=%s\n", pad.UTF8String, class_getName([s class]), [get(s, @"semantic") description].UTF8String, [get(s, @"vectorCount") description].UTF8String,
                             [get(s, @"componentsPerVector") description].UTF8String, [get(s, @"bytesPerComponent") description].UTF8String, [get(s, @"dataStride") description].UTF8String, [get(s, @"dataOffset") description].UTF8String, (unsigned long)[(NSData *)get(s, @"data") length], [get(s, @"usesFloatComponents") description].UTF8String);
    NSArray *el = get(mesh, @"meshElements") ?: get(mesh, @"geometryElements") ?: get(mesh, @"elements");
    for (id e in el) printf("%s    element type=%s count=%s bytes=%s data=%lu\n", pad.UTF8String, [get(e, @"primitiveType") description].UTF8String, [get(e, @"primitiveCount") description].UTF8String, [get(e, @"bytesPerIndex") description].UTF8String, (unsigned long)[(NSData *)get(e, @"data") length]);
    printf("%s    subdivision=%s\n", pad.UTF8String, [(get(model, @"subdivisionLevel") ?: get(mesh, @"subdivisionLevel")) description].UTF8String ?: "?");
    for (id m in get(model, @"materials") ?: get(node, @"materials")) {
      printf("%s    material %s model=%s\n", pad.UTF8String, [get(m, @"name") description].UTF8String, [get(m, @"lightingModelName") description].UTF8String);
      for (NSString *p in @[ @"diffuse", @"metalness", @"roughness", @"normal", @"emission", @"ambientOcclusion", @"transparent", @"multiply", @"selfIllumination", @"specular" ]) {
        id prop = get(m, p); id c = get(prop, @"contents");
        if (c) printf("%s      %s = %s intensity=%s\n", pad.UTF8String, p.UTF8String, brief(c).UTF8String, [get(prop, @"intensity") description].UTF8String);
      }
      NSDictionary *sh = get(m, @"shaderModifiers");
      for (id k in sh) printf("%s      shader %s: %s\n", pad.UTF8String, [k description].UTF8String, [[sh[k] description] substringToIndex:MIN([[sh[k] description] length], meshes < 14 ? 1500 : 200)].UTF8String);
    }
  }
  id sk = get(node, @"skinner"), mo = get(node, @"morpher");
  if (sk) printf("%s  skinner bones=%lu weights=%s indices=%s\n", pad.UTF8String, (unsigned long)[get(sk, @"bones") count], brief(get(sk, @"boneWeights")).UTF8String, brief(get(sk, @"boneIndices")).UTF8String);
  if (mo) printf("%s  morpher targets=%lu weights=%s mode=%s\n", pad.UTF8String, (unsigned long)[get(mo, @"targets") count], brief(get(mo, @"weights")).UTF8String, [get(mo, @"calculationMode") description].UTF8String);
  for (id c in get(node, @"childNodes")) walk(c, depth + 1);
}
static void keep(id image, NSString *path) {
  id one = [image isKindOfClass:NSArray.class] ? [image firstObject] : image;
  if (one && CFGetTypeID((__bridge CFTypeRef)one) == CGImageGetTypeID()) one = [UIImage imageWithCGImage:(__bridge CGImageRef)one];
  printf("%s: %s\n", path.lastPathComponent.UTF8String, brief(one).UTF8String);
  if ([one isKindOfClass:UIImage.class]) [UIImagePNGRepresentation(one) writeToFile:path atomically:YES];
}
int main(int argc, char **argv) {
  @autoreleasepool {
    setvbuf(stdout, NULL, _IOLBF, 0);
    NSString *out = @(argv[1]);
    for (NSString *f in @[ @"AvatarKit", @"AvatarPersistence", @"AvatarUI" ]) dlopen([NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", f, f].UTF8String, RTLD_NOW);
    for (NSString *n in @[ @"VFXNode", @"VFXModel", @"VFXGeometry", @"VFXMesh", @"VFXMeshSource", @"VFXMeshElement", @"VFXGeometrySource", @"VFXGeometryElement", @"VFXMaterial", @"VFXMaterialProperty", @"VFXMorpher", @"VFXSkinner", @"VFXWorld", @"VFXScene", @"VFXLight", @"VFXCamera", @"VFXRenderer", @"AVTColorPreset", @"AVTMemojiDescriptor" ]) { Class c = NSClassFromString(n); if (c) dump(c); else printf("@ no %s\n", n.UTF8String); }
    unsigned n; Class *all = objc_copyClassList(&n);
    printf("VFX classes:"); for (unsigned i = 0; i < n; i++) if (strncmp(class_getName(all[i]), "VFX", 3) == 0) printf(" %s", class_getName(all[i])); printf("\n");
    @try {
      id memoji = GET(NSClassFromString(@"AVTMemoji"), @"neutralMemoji");
      printf("== avatar node\n"); walk(get(memoji, @"avatarNode"), 0);
      printf("== lights\n"); id lights = get(memoji, @"lightingNode"); if (lights) walk(lights, 0);
      printf("== options\n");
      dlsym(RTLD_DEFAULT, "x");
      id img = ((id (*)(id, SEL, CGSize, double, id))objc_msgSend)(memoji, S("snapshotWithSize:scale:options:"), CGSizeMake(1024, 1024), 2, @{});
      keep(img, [out stringByAppendingPathComponent:@"snap-2048.png"]);
      Class sc = NSClassFromString(@"AVTStickerConfiguration");
      NSArray *names = ((id (*)(id, SEL, id))objc_msgSend)(sc, S("availableStickerNamesForMemojiInStickerPack:"), @"stickers");
      __block int left = 0;
      for (NSString *name in @[ names.firstObject ?: @"", @"wink" ]) {
        id config = ((id (*)(id, SEL, id, id))objc_msgSend)(sc, S("stickerConfigurationForMemojiInStickerPack:stickerName:"), @"stickers", name); if (!config) continue;
        id g = ((id (*)(id, SEL, id))objc_msgSend)([NSClassFromString(@"AVTStickerGenerator") alloc], S("initWithAvatar:"), memoji);
        id o = [NSClassFromString(@"AVTStickerGeneratorOptions") new];
        printf("sticker defaults size %s scale %s mode %s mult %s\n", [get(o, @"size") description].UTF8String, [get(o, @"scaleFactor") description].UTF8String, [get(o, @"contentMode") description].UTF8String, [get(o, @"sizeMultiplier") description].UTF8String);
        [o setValue:@1024 forKey:@"size"]; [o setValue:@2 forKey:@"scaleFactor"];
        left++; ((void (*)(id, SEL, id, id, id))objc_msgSend)(g, S("stickerImageWithConfiguration:options:completionHandler:"), config, o, ^(id im) { keep(im, [out stringByAppendingPathComponent:[NSString stringWithFormat:@"big-%@.png", name]]); left--; });
        id po = [NSClassFromString(@"AVTStickerGeneratorPosterOptions") new]; [po setValue:@2 forKey:@"scaleFactor"];
        left++; ((void (*)(id, SEL, id, id, id))objc_msgSend)(g, S("posterWithConfiguration:options:completionHandler:"), config, po, ^(id im) { keep(im, [out stringByAppendingPathComponent:[NSString stringWithFormat:@"poster-%@.png", name]]); left--; });
        for (int i = 0; i < 100 && left > 0; i++) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
      }
    } @catch (NSException *e) { printf("stopped: %s\n", e.description.UTF8String); }
  }
  return 0;
}

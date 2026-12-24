// How to dress a Memoji: which calls set a part and its colour, and whether the saved recipe keeps them. Run in the simulator.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#define S(x) NSSelectorFromString(@x)

static void methods(Class c, NSArray *words) {
  printf("@ %s : %s\n", class_getName(c), class_getSuperclass(c) ? class_getName(class_getSuperclass(c)) : "");
  for (int k = 0; k < 2; k++) {
    unsigned n; Method *m = class_copyMethodList(k ? c : object_getClass(c), &n);
    for (unsigned i = 0; i < n; i++) {
      NSString *s = @(sel_getName(method_getName(m[i])));
      BOOL hit = words.count == 0;
      for (NSString *w in words) if ([s.lowercaseString containsString:w]) hit = YES;
      if (hit) printf("  %s %s  %.80s\n", k ? "-" : "+", s.UTF8String, method_getTypeEncoding(m[i]) ?: "");
    }
    free(m);
  }
}
static id call(id o, NSString *sel, NSArray *args) {
  SEL s = NSSelectorFromString(sel);
  if (![o respondsToSelector:s]) { printf("   (no %s)\n", sel.UTF8String); return nil; }
  NSMethodSignature *sig = [o methodSignatureForSelector:s];
  NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig]; inv.target = o; inv.selector = s;
  for (NSUInteger i = 0; i < args.count; i++) {
    id a = args[i]; const char *t = [sig getArgumentTypeAtIndex:i + 2];
    if (t[0] == '@') [inv setArgument:&a atIndex:i + 2];
    else if (t[0] == 'q' || t[0] == 'Q' || t[0] == 'l' || t[0] == 'L') { long v = [a longValue]; [inv setArgument:&v atIndex:i + 2]; }
    else if (t[0] == 'i' || t[0] == 'I') { int v = [a intValue]; [inv setArgument:&v atIndex:i + 2]; }
    else if (t[0] == 'B' || t[0] == 'c') { BOOL v = [a boolValue]; [inv setArgument:&v atIndex:i + 2]; }
    else if (t[0] == 'd') { double v = [a doubleValue]; [inv setArgument:&v atIndex:i + 2]; }
    else { printf("   (arg type %s)\n", t); return nil; }
  }
  @try { [inv invoke]; } @catch (NSException *e) { printf("   threw %s\n", e.description.UTF8String); return nil; }
  const char *r = sig.methodReturnType;
  if (r[0] == '@') { __unsafe_unretained id v = nil; [inv getReturnValue:&v]; return v; }
  if (r[0] == 'B' || r[0] == 'c') { BOOL v; [inv getReturnValue:&v]; return @(v); }
  if (r[0] == 'q' || r[0] == 'Q') { long v; [inv getReturnValue:&v]; return @(v); }
  return @"(void)";
}
static NSString *d(id v) { NSString *s = [[v description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "]; return s.length > 220 ? [s substringToIndex:220] : (s ?: @"nil"); }

int main(int argc, const char **argv) { @autoreleasepool {
  setvbuf(stdout, NULL, _IOLBF, 0);
  for (NSString *f in @[ @"AvatarKit", @"AvatarPersistence", @"AvatarUI" ]) dlopen([NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", f, f].UTF8String, RTLD_NOW);
  NSArray *w = @[ @"preset", @"color", @"category", @"datarepresentation", @"copy", @"descriptor", @"update" ];
  for (NSString *n in @[ @"AVTMemoji", @"AVTAvatar", @"AVTPreset", @"AVTColorPreset", @"AVTMemojiDescriptor", @"AVTAvatarConfiguration", @"AVTAvatarDescriptor" ]) { Class c = NSClassFromString(n); if (c) methods(c, w); else printf("@ no %s\n", n.UTF8String); }
  Class P = NSClassFromString(@"AVTPreset"), C = NSClassFromString(@"AVTColorPreset"), M = NSClassFromString(@"AVTMemoji");
  id memoji = call(M, @"neutralMemoji", @[]);
  printf("memoji %s\n", d(memoji).UTF8String);
  for (NSNumber *cat in @[ @4, @5, @34 ]) {
    NSArray *all = call(P, @"availablePresetsForCategory:", @[ cat ]);
    NSString *want = cat.intValue == 4 ? @"mage" : cat.intValue == 5 ? @"round" : @"zipupHoodie";
    id pick = nil; for (id p in all) if ([[p valueForKey:@"identifier"] isEqual:want]) pick = p;
    printf("== category %d pick %s\n", cat.intValue, d(pick).UTF8String);
    printf(" before: %s\n", d(call(memoji, @"presetForCategory:", @[ cat ])).UTF8String);
    id r = call(memoji, @"setPreset:forCategory:", @[ pick ?: [NSNull null], cat ]);
    if (!r) r = call(memoji, @"setPreset:", @[ pick ?: [NSNull null] ]);
    printf(" set -> %s after: %s\n", d(r).UTF8String, d(call(memoji, @"presetForCategory:", @[ cat ])).UTF8String);
    NSArray *shades = call(P, @"colorPresetsForCategory:", @[ cat ]);
    printf(" shades %lu first %s\n", (unsigned long)shades.count, d(shades.firstObject).UTF8String);
    if (!shades.count) shades = call(C, @"colorPresetsForCategory:", @[ cat ]);
    id red = nil; for (id s in shades) if ([[[s valueForKey:@"name"] description].lowercaseString containsString:(cat.intValue == 34 ? @"red" : @"black")]) red = s;
    if (red) {
      id r2 = call(memoji, @"setColorPreset:forCategory:colorIndex:", @[ red, cat, @0 ]);
      if (!r2) r2 = call(memoji, @"setColorPreset:forCategory:", @[ red, cat ]);
      printf(" colour %s -> %s now %s\n", d(red).UTF8String, d(r2).UTF8String, d(call(memoji, @"colorPresetForCategory:colorIndex:", @[ cat, @0 ]) ?: call(memoji, @"colorPresetForCategory:", @[ cat ])).UTF8String);
    }
  }
  NSData *data = call(memoji, @"dataRepresentation", @[]);
  printf("data %lu bytes\n", (unsigned long)data.length);
  if (data) {
    NSError *err = nil;
    id back = ((id (*)(id, SEL, id, NSError **))objc_msgSend)((id)NSClassFromString(@"AVTAvatar"), S("avatarWithDataRepresentation:error:"), data, &err);
    printf("back %s err %s\n", d(back).UTF8String, d(err).UTF8String);
    for (NSNumber *cat in @[ @4, @5, @34 ]) printf(" back %d: %s\n", cat.intValue, d(call(back, @"presetForCategory:", @[ cat ])).UTF8String);
    [data writeToFile:[@(argv[1]) stringByAppendingPathComponent:@"dressed.avatar"] atomically:YES];
  }
} return 0; }

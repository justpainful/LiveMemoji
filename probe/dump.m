// Prints the classes of AvatarKit and AvatarUI as the running system has them.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>

static void methods(Class c, char sign) {
  unsigned n = 0;
  Method *m = class_copyMethodList(c, &n);
  for (unsigned i = 0; i < n; i++)
    printf("  %c %s  %s\n", sign, sel_getName(method_getName(m[i])), method_getTypeEncoding(m[i]) ?: "");
  free(m);
}

int main(int argc, const char **argv) {
  @autoreleasepool {
    const char *names[] = {"AvatarKit", "AvatarUI", "AvatarPersistence", "AvatarKitContent"};
    for (int f = 0; f < 4; f++) {
      NSString *p = [NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%s.framework/%s", names[f], names[f]];
      void *h = dlopen(p.UTF8String, RTLD_NOW);
      printf("#### %s %s\n", names[f], h ? "loaded" : dlerror());
      if (!h) continue;
      const char *image = NULL;
      unsigned ni = 0;
      const char **images = objc_copyImageNames(&ni);
      NSString *tail = [NSString stringWithFormat:@"/%s.framework/%s", names[f], names[f]];
      for (unsigned i = 0; i < ni; i++) if ([@(images[i]) hasSuffix:tail]) image = images[i];
      if (!image) { printf("no image found\n"); continue; }
      unsigned nc = 0;
      const char **cs = objc_copyClassNamesForImage(image, &nc);
      for (unsigned i = 0; i < nc; i++) {
        Class c = objc_getClass(cs[i]);
        if (!c) continue;
        Class s = class_getSuperclass(c);
        printf("@ %s : %s\n", cs[i], s ? class_getName(s) : "-");
        methods(object_getClass(c), '+');
        methods(c, '-');
      }
    }
  }
  return 0;
}

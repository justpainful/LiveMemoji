// Lists every part Apple's Memoji can wear, by category. Run in the simulator.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/message.h>
#define S(x) NSSelectorFromString(@x)
int main(int argc, const char **argv) { @autoreleasepool {
  for (NSString *f in @[ @"AvatarKit", @"AvatarPersistence", @"AvatarUI" ]) dlopen([NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", f, f].UTF8String, RTLD_NOW);
  Class P = NSClassFromString(@"AVTPreset"), M = NSClassFromString(@"AVTMemoji");
  @try { printf("neutral: %s\n", [[((id (*)(id, SEL))objc_msgSend)((id)M, S("neutralMemojiPresetsIdentifiersPerCategory")) description] UTF8String]); } @catch (NSException *e) { printf("%s\n", e.description.UTF8String); }
  for (long c = 0; c < 48; c++) { @try {
    NSArray *all = ((id (*)(id, SEL, long))objc_msgSend)((id)P, S("availablePresetsForCategory:"), c);
    if (!all.count) continue;
    unsigned long colours = ((unsigned long (*)(id, SEL, long))objc_msgSend)((id)P, S("editableColorCountForCategory:"), c);
    NSArray *shades = ((id (*)(id, SEL, long))objc_msgSend)((id)P, S("colorPresetsForCategory:"), c);
    printf("## category %ld: %lu parts, %lu colours of %lu\n", c, (unsigned long)all.count, colours, (unsigned long)shades.count);
    for (id p in all) printf("%s | %s | %s\n", [[p valueForKey:@"identifier"] description].UTF8String, [[p valueForKey:@"localizedName"] description].UTF8String, [[[p valueForKey:@"tags"] description] stringByReplacingOccurrencesOfString:@"\n" withString:@""].UTF8String);
    if (shades.count) printf("shades: %s\n", [[[shades valueForKey:@"name"] componentsJoinedByString:@" "] UTF8String]);
    fflush(stdout);
  } @catch (NSException *e) { printf("## category %ld: %s\n", c, e.description.UTF8String); } }
} return 0; }

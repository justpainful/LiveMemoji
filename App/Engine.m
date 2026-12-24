#import "Engine.h"
#import <Contacts/Contacts.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <simd/simd.h>

#define SEND(ret, ...) ((ret (*)(id, SEL, ##__VA_ARGS__))objc_msgSend)

#pragma mark - Store the editor saves into

/// Stands in for the system's Memoji library, so Apple's editor saves into this app.
@interface OwnStore : NSObject
@property (copy) void (^note)(NSString *);
@property (copy, nullable) void (^saved)(NSData *);
@end

@implementation OwnStore
- (NSArray *)avatarsForFetchRequest:(id)request error:(NSError **)error { return @[]; }
- (void)fetchAvatarsForFetchRequest:(id)request completionHandler:(void (^)(NSArray *, NSError *))done { if (done) done(@[], nil); }
- (BOOL)canCreateAvatar { return YES; }
- (BOOL)canCreateAvatarWithError:(NSError **)error { return YES; }
- (void)saveAvatarRecord:(id)record thumbnailAvatar:(id)avatar completionBlock:(void (^)(BOOL, NSError *))done
    thumbnailGenerationCompletionBlock:(void (^)(BOOL, NSError *))drawn {
  NSData *data = [record respondsToSelector:NSSelectorFromString(@"avatarData")] ? [record valueForKey:@"avatarData"] : nil;
  self.note([NSString stringWithFormat:@"editor saved %lu bytes", (unsigned long)data.length]);
  if (data && self.saved) self.saved(data);
  if (done) done(YES, nil);
  if (drawn) drawn(YES, nil);
}
- (void)deleteAvatar:(id)a completionHandler:(void (^)(BOOL, NSError *))done { if (done) done(YES, nil); }
- (void)deleteAvatarWithIdentifier:(id)a completionBlock:(void (^)(BOOL, NSError *))done { if (done) done(YES, nil); }
- (id)recentStickersForFetchRequest:(id)request error:(NSError **)error { return @[]; }
- (void)setImageHandlingDelegate:(id)d {}
- (void)setStickerBackendDelegate:(id)d {}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel {
  NSMethodSignature *known = [super methodSignatureForSelector:sel];
  if (known) return known;
  self.note([NSString stringWithFormat:@"store was asked for %@", NSStringFromSelector(sel)]);
  NSMutableString *types = [NSMutableString stringWithString:@"@@:"];
  for (NSUInteger i = 0; i < [NSStringFromSelector(sel) componentsSeparatedByString:@":"].count - 1; i++) [types appendString:@"@"];
  return [NSMethodSignature signatureWithObjCTypes:types.UTF8String];
}
- (void)forwardInvocation:(NSInvocation *)call { id none = nil; [call setReturnValue:&none]; }
@end

#pragma mark - Engine

@implementation Engine {
  NSMutableString *_log;
  NSString *_before;
  UIView *_view;
  id _avatar;
  NSMutableDictionary<NSString *, id> *_configs;
  NSMutableArray<NSString *> *_names;
  CADisplayLink *_link;
  BOOL _busy, _following;
  NSUInteger _turn;
  double _clock, _last, _until, _nextBlink;      // idle time only runs while drawing
  BOOL _asleep;
  NSTimer *_nap;
  NSData *_data;
  BOOL _guest;
  NSUInteger _route;                              // which way of making stills works here
  NSMutableArray *_keep;
  OwnStore *_store;
  void (^_editorDone)(NSData *);
}

+ (Engine *)shared {
  static Engine *one;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ one = [Engine new]; });
  return one;
}

- (instancetype)init {
  self = [super init];
  _log = [NSMutableString string];
  _names = [NSMutableArray array];
  _configs = [NSMutableDictionary dictionary];
  _keep = [NSMutableArray array];
  NSUserDefaults *kept = NSUserDefaults.standardUserDefaults;
  _route = [kept integerForKey:@"still.route.3"];
  if ([kept boolForKey:@"still.busy.3"]) {          // the app stopped while making one: go on with the next way
    _route++;
    [kept setInteger:_route forKey:@"still.route.3"];
    [kept setBool:NO forKey:@"still.busy.3"];
  }
  NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
  _before = [NSString stringWithContentsOfURL:[docs URLByAppendingPathComponent:@"report.txt"] encoding:NSUTF8StringEncoding error:nil];
  UIDevice *d = UIDevice.currentDevice;
  [self note:[NSString stringWithFormat:@"%@ %@", d.systemName, d.systemVersion]];
  return self;
}

- (instancetype)initAsGuest {
  self = [super init];
  _guest = YES;
  _names = [NSMutableArray array];
  _configs = [NSMutableDictionary dictionary];
  _keep = [NSMutableArray array];
  return self;
}

- (void)close {
  [_nap invalidate]; _nap = nil;
  [_link invalidate]; _link = nil;
  [self draw:NO];
  [_view removeFromSuperview];
  _avatar = nil;
}

- (NSData *)recipe {
#if DEBUG
  Class sample = NSClassFromString(@"AVTMemoji");                 // the simulator has nobody's Memoji
  SEL plain = NSSelectorFromString(@"neutralMemojiDataRepresentation");
  if (!_data && [sample respondsToSelector:plain]) return SEND(id)((id)sample, plain);
#endif
  return _data;
}

- (BOOL)accepts:(NSData *)recipe {
  if (recipe.length == 0 || recipe.length > 200000 || ![self load]) return NO;
  @try {
    Class c = [self class:@"AVTAvatar" plus:@"canLoadDataRepresentation:"];
    return c && SEND(BOOL, id)((id)c, NSSelectorFromString(@"canLoadDataRepresentation:"), recipe);
  } @catch (NSException *e) { [self note:[@"accepts: " stringByAppendingString:e.description]]; return NO; }
}

- (void)note:(NSString *)line {
  if (_guest) { [Engine.shared note:[@"friend: " stringByAppendingString:line]]; return; }
  NSLog(@"[engine] %@", line);
  @synchronized(_log) {
    [_log appendFormat:@"%@\n", line];
    NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    [_log writeToURL:[docs URLByAppendingPathComponent:@"report.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
  }
}

- (NSString *)report { @synchronized(_log) { return _before ? [NSString stringWithFormat:@"%@\n--- the time before\n%@", _log, _before] : [_log copy]; } }
- (UIView *)view { return _view; }
- (NSArray<NSString *> *)reactions { return _names; }
- (NSString *)titleForReaction:(NSString *)name {
  id title = nil;
  @try { title = [_configs[name] valueForKey:@"localizedName"]; } @catch (NSException *e) {}
  return [title isKindOfClass:NSString.class] && [title length] ? title : [name stringByReplacingOccurrencesOfString:@"_" withString:@" "];
}

/// A class that also answers to a selector, or nil with a line in the report.
- (Class)class:(NSString *)name plus:(NSString *)sel {
  Class c = NSClassFromString(name);
  if (!c) { [self note:[name stringByAppendingString:@" missing"]]; return nil; }
  if (sel && ![c respondsToSelector:NSSelectorFromString(sel)]) { [self note:[NSString stringWithFormat:@"+[%@ %@] missing", name, sel]]; return nil; }
  return c;
}
- (BOOL)can:(id)target do:(NSString *)sel {
  if (!target) return NO;
  if ([target respondsToSelector:NSSelectorFromString(sel)]) return YES;
  [self note:[NSString stringWithFormat:@"-[%@ %@] missing", NSStringFromClass([target class]), sel]];
  return NO;
}

- (BOOL)load {
  if (_ready) return YES;
  for (NSString *f in @[ @"AvatarKit", @"AvatarPersistence", @"AvatarUI" ]) {
    NSString *path = [NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework/%@", f, f];
    BOOL ok = dlopen(path.UTF8String, RTLD_NOW) != NULL;
    [self note:[NSString stringWithFormat:@"%@ %@", f, ok ? @"loaded" : @(dlerror() ?: "not loaded")]];
  }
  @try {
    Class view = [self class:@"AVTView" plus:nil];
    if (!view) return NO;
    _view = [[view alloc] initWithFrame:CGRectMake(0, 0, 360, 360)];
    _view.backgroundColor = UIColor.clearColor;
    _view.opaque = NO;
    if ([_view respondsToSelector:@selector(setRendersContinuously:)]) SEND(void, BOOL)(_view, @selector(setRendersContinuously:), YES);

    Class sticker = [self class:@"AVTStickerConfiguration" plus:@"availableStickerNamesForMemojiInStickerPack:"];
    for (NSString *pack in @[ @"stickers", @"posesPack" ]) {
      NSArray *names = sticker ? SEND(id, id)((id)sticker, NSSelectorFromString(@"availableStickerNamesForMemojiInStickerPack:"), pack) : nil;
      for (NSString *n in names) {
        if (_configs[n]) continue;
        id c = SEND(id, id, id)((id)sticker, NSSelectorFromString(@"stickerConfigurationForMemojiInStickerPack:stickerName:"), pack, n);
        if (c) { _configs[n] = c; [_names addObject:n]; }
      }
    }
    [self note:[NSString stringWithFormat:@"%lu reactions: %@", (unsigned long)_names.count, [_names componentsJoinedByString:@" "]]];
    [self note:[NSString stringWithFormat:@"frame rate %d, playing %d, paused %d, stills by way %lu", [_view respondsToSelector:NSSelectorFromString(@"setPreferredFramesPerSecond:")],
                [_view respondsToSelector:NSSelectorFromString(@"setPlaying:")], [_view respondsToSelector:NSSelectorFromString(@"setPaused:")], (unsigned long)_route]];
    [self rate];
    _ready = YES;
  } @catch (NSException *e) { [self note:[@"load: " stringByAppendingString:e.description]]; }
  return _ready;
}

#pragma mark Reading

- (void)readOwn:(void (^)(NSArray<NSData *> *))done {
  __block BOOL answered = NO;
  void (^answer)(NSArray *) = ^(NSArray *a) {
    dispatch_async(dispatch_get_main_queue(), ^{ if (answered) return; answered = YES; done(a); });
  };
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
    if (!answered) { [self note:@"library: no answer in 8 s"]; answer(@[]); }
  });
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSMutableArray *found = [NSMutableArray array];
    @try {
      Class request = [self class:@"AVTAvatarFetchRequest" plus:@"requestForCustomAvatars"];
      id store = nil;
      Class persistent = NSClassFromString(@"AVTPAvatarStore");
      if ([persistent instancesRespondToSelector:NSSelectorFromString(@"initWithDomainIdentifier:")])
        store = SEND(id, id)([persistent alloc], NSSelectorFromString(@"initWithDomainIdentifier:"), NSBundle.mainBundle.bundleIdentifier);
      if (!store) store = [[self class:@"AVTAvatarStore" plus:nil] new];
      [self note:[NSString stringWithFormat:@"library store: %@", store ? NSStringFromClass([store class]) : @"none"]];
      if (request && [self can:store do:@"avatarsForFetchRequest:error:"]) {
        NSError *err = nil;
        id query = SEND(id)((id)request, NSSelectorFromString(@"requestForCustomAvatars"));
        NSArray *records = SEND(id, id, NSError **)(store, NSSelectorFromString(@"avatarsForFetchRequest:error:"), query, &err);
        [self note:[NSString stringWithFormat:@"library: %@ found, error: %@", records ? @(records.count) : @"nothing",
                    err ? [NSString stringWithFormat:@"%@ %ld", err.domain, (long)err.code] : @"none"]];
        for (id r in records) {
          NSData *d = [r respondsToSelector:NSSelectorFromString(@"avatarData")] ? [r valueForKey:@"avatarData"] : nil;
          if (d) [found addObject:d];
        }
      }
    } @catch (NSException *e) { [self note:[@"library: " stringByAppendingString:e.description]]; }
    answer(found);
  });
}

- (void)readFromMyCard:(void (^)(NSData *))done {
  CNContactStore *contacts = [CNContactStore new];
  [contacts requestAccessForEntityType:CNEntityTypeContacts completionHandler:^(BOOL ok, NSError *error) {
    NSData *data = nil;
    @try {
      SEL me = NSSelectorFromString(@"_crossPlatformUnifiedMeContactWithKeysToFetch:error:");
      if (![contacts respondsToSelector:me]) me = NSSelectorFromString(@"unifiedMeContactWithKeysToFetch:error:");
      if (!ok) [self note:@"card: contacts not allowed"];
      else if ([self can:contacts do:NSStringFromSelector(me)]) {
        NSError *err = nil;
        id card = SEND(id, id, NSError **)(contacts, me, @[ @"memojiMetadata" ], &err);
        if (card) data = [card valueForKey:@"memojiMetadata"];
        [self note:[NSString stringWithFormat:@"card: %@, %lu bytes, error: %@", card ? @"found" : @"none", (unsigned long)data.length,
                    err ? [NSString stringWithFormat:@"%@ %ld", err.domain, (long)err.code] : @"none"]];
      }
    } @catch (NSException *e) { [self note:[@"card: " stringByAppendingString:e.name]]; }
    dispatch_async(dispatch_get_main_queue(), ^{ done(data); });
  }];
}

#pragma mark Showing

- (BOOL)show:(NSData *)memoji {
  if (![self load]) return NO;
  @try {
    id avatar = nil;
    if (memoji) {
      Class c = [self class:@"AVTAvatar" plus:@"avatarWithDataRepresentation:error:"];
      NSError *err = nil;
      if (c) avatar = SEND(id, id, NSError **)((id)c, NSSelectorFromString(@"avatarWithDataRepresentation:error:"), memoji, &err);
      if (!avatar) { [self note:[NSString stringWithFormat:@"could not open this Memoji: %@ %ld", err.domain, (long)err.code]]; return NO; }
    } else {
      Class c = [self class:@"AVTMemoji" plus:@"neutralMemoji"];
      if (c) avatar = SEND(id)((id)c, NSSelectorFromString(@"neutralMemoji"));
    }
    if (!avatar || ![self can:_view do:@"setAvatar:"]) return NO;
    // remembered until the face has been on screen for a while: if drawing stops the app, the next start does not try again by itself
    NSUserDefaults *kept = NSUserDefaults.standardUserDefaults;
    NSString *flag = _guest ? @"drawing.friend" : @"drawing";     // a friend's face can never stop the owner's
    [kept setBool:YES forKey:flag]; [kept synchronize];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      if ([kept boolForKey:flag]) [self note:@"drawn for 6 s"];
      [kept setBool:NO forKey:flag];
    });
    _avatar = avatar;
    _data = memoji;
    SEND(void, id)(_view, NSSelectorFromString(@"setAvatar:"), avatar);
    [self note:[NSString stringWithFormat:@"showing %@ (%@)", NSStringFromClass([avatar class]), memoji ? @"own" : @"neutral"]];
    [self startIdle];
    return YES;
  } @catch (NSException *e) { [self note:[@"show: " stringByAppendingString:e.description]]; return NO; }
}

/// Drawing every frame costs battery, so the view only does it while something moves.
- (void)draw:(BOOL)on {
  if ([_view respondsToSelector:@selector(setRendersContinuously:)]) SEND(void, BOOL)(_view, @selector(setRendersContinuously:), on);
}

- (void)startIdle {
  _busy = NO;
  if (!_link) {
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(idle:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    [self rate];
  }
  [self stir];
}

- (void)rate {
  float fps = _saving ? 30 : 60;
  _link.preferredFrameRateRange = CAFrameRateRangeMake(fps - 10, fps, fps);
  SEL set = NSSelectorFromString(@"setPreferredFramesPerSecond:");
  if ([_view respondsToSelector:set]) SEND(void, NSInteger)(_view, set, (NSInteger)fps);
}

- (void)setSaving:(BOOL)on {
  _saving = on;
  _until = 0;
  [self rate];
  if (!_busy && !_following) [self stir];
}

- (void)stir { [self moveFor:_saving ? 12 : 1e9]; }

- (void)moveFor:(double)seconds {
  [_nap invalidate]; _nap = nil;
  if (_asleep || !_link) return;
  double now = CACurrentMediaTime();
  _until = MAX(_until, now + seconds);
  if (_nextBlink < now) _nextBlink = now + 0.15;
  _last = 0;
  _link.paused = NO;
  [self draw:YES];
}

- (void)setAwake:(BOOL)on {
  if (_asleep == !on) return;
  _asleep = !on;
  if (on) { [self stir]; return; }
  if (_following) [self followFace:NO];
  [_nap invalidate]; _nap = nil;
  _until = 0;
  _link.paused = YES;
  [self draw:NO];
}

/// Breathing, glancing around and blinking while nothing else is going on. When saving power it calms down if left alone: then only a blink and a small glance now and then.
- (void)idle:(CADisplayLink *)link {
  if (_busy || _following || !_avatar) return;
  @try {
    double now = link.timestamp;
    if (now > _until) {
      link.paused = YES;
      [self draw:NO];
      __weak Engine *weak = self;
      _nap = [NSTimer scheduledTimerWithTimeInterval:3 + arc4random_uniform(300) / 100.0 repeats:NO block:^(NSTimer *x) { [weak moveFor:0.9]; }];
      return;
    }
    if (_last > 0) _clock += MIN(now - _last, 0.1);
    _last = now;
    double t = _clock;
    double b = (now - _nextBlink) / 0.18, blink = b < 0 ? 0 : b < 1 ? sin(b * M_PI) : 0;
    if (b >= 1) _nextBlink = now + 2.2 + arc4random_uniform(300) / 100.0;
    double look = sin(t * 0.45) * sin(t * 0.17), smile = 0.35 + 0.2 * sin(t * 0.3);
    Class poseClass = NSClassFromString(@"AVTAvatarPose");
    id pose = [SEND(id)((id)poseClass, NSSelectorFromString(@"neutralPose")) copy];
    SEL set = NSSelectorFromString(@"setWeight:forBlendShapeNamed:"), turn = NSSelectorFromString(@"setNeckOrientation:");
    if (![pose respondsToSelector:set] || ![_avatar respondsToSelector:NSSelectorFromString(@"setPose:")]) {
      [self note:@"idle: pose calls missing"];
      [_link invalidate]; _link = nil;
      return;
    }
    NSDictionary *w = @{ @"eyeBlink_L" : @(blink), @"eyeBlink_R" : @(blink), @"mouthSmile_L" : @(smile), @"mouthSmile_R" : @(smile),
                         @"browInnerUp" : @(0.15 + 0.15 * sin(t * 0.5)),
                         @"eyeLookOut_L" : @(MAX(0, look) * 0.6), @"eyeLookIn_R" : @(MAX(0, look) * 0.6),
                         @"eyeLookIn_L" : @(MAX(0, -look) * 0.6), @"eyeLookOut_R" : @(MAX(0, -look) * 0.6) };
    [w enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSNumber *v, BOOL *stop) { SEND(void, double, id)(pose, set, v.doubleValue, k); }];
    if ([pose respondsToSelector:turn]) {
      simd_quatf q = simd_mul(simd_quaternion((float)(look * 0.22), simd_make_float3(0, 1, 0)),
                              simd_mul(simd_quaternion((float)(sin(t * 0.9) * 0.03), simd_make_float3(1, 0, 0)),
                                       simd_quaternion((float)(sin(t * 0.6) * 0.04), simd_make_float3(0, 0, 1))));
      SEND(void, simd_quatf)(pose, turn, q);
    }
    SEL hold = NSSelectorFromString(@"lockAvatar"), let = NSSelectorFromString(@"unlockAvatar");   // the drawing runs on its own queue
    BOOL can = [_view respondsToSelector:hold] && [_view respondsToSelector:let];
    if (can) SEND(void)(_view, hold);
    @try { SEND(void, id)(_avatar, NSSelectorFromString(@"setPose:"), pose); }
    @finally { if (can) SEND(void)(_view, let); }
  } @catch (NSException *e) {
    [self note:[@"idle: " stringByAppendingString:e.description]];
    [_link invalidate]; _link = nil;
  }
}

- (void)react:(NSString *)name {
  id config = _configs[name];
  SEL go = NSSelectorFromString(@"transitionToStickerConfiguration:duration:completionHandler:");
  if (!config || _following || ![self can:_view do:NSStringFromSelector(go)]) return;
  NSUInteger turn = ++_turn;
  _busy = YES;
  [_nap invalidate]; _nap = nil;
  _until = MAX(_until, CACurrentMediaTime() + 6);
  [self draw:YES];
  @try {
    SEND(void, id, double, id)(_view, go, config, 0.35, ^{});
    [self note:[@"reaction " stringByAppendingString:name]];
  } @catch (NSException *e) { [self note:[@"reaction: " stringByAppendingString:e.description]]; }
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
    if (turn == self->_turn) [self rest:turn];
  });
}

- (void)rest:(NSUInteger)turn {
  @try {
    id neutral = SEND(id)((id)NSClassFromString(@"AVTAvatarPose"), NSSelectorFromString(@"neutralPose"));
    SEL go = NSSelectorFromString(@"transitionToPose:duration:completionHandler:");
    if (neutral && [self can:_view do:NSStringFromSelector(go)]) SEND(void, id, double, id)(_view, go, neutral, 0.35, ^{});
  } @catch (NSException *e) { [self note:[@"rest: " stringByAppendingString:e.description]]; }
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{
    if (turn == self->_turn && !self->_following) [self startIdle];
  });
}

- (void)followFace:(BOOL)on {
  if (![self can:_view do:@"setEnableFaceTracking:"]) return;
  _following = on;
  if (on) { [_nap invalidate]; _nap = nil; [self draw:YES]; }
  @try {
    SEND(void, BOOL)(_view, NSSelectorFromString(@"setEnableFaceTracking:"), on);
    [self note:on ? @"following the face" : @"stopped following"];
  } @catch (NSException *e) { _following = NO; [self note:[@"face: " stringByAppendingString:e.description]]; }
  if (!on) [self rest:++_turn];
}

#pragma mark Stills

/// A second copy of the Memoji, so the one on screen is left alone.
- (id)spare:(NSData *)data {
  if (data) return SEND(id, id, NSError **)((id)NSClassFromString(@"AVTAvatar"), NSSelectorFromString(@"avatarWithDataRepresentation:error:"), data, NULL);
  return SEND(id)((id)NSClassFromString(@"AVTMemoji"), NSSelectorFromString(@"neutralMemoji"));
}

#pragma mark Clothes

- (NSData *)dress:(NSData *)memoji parts:(NSDictionary<NSNumber *, NSString *> *)parts colours:(NSDictionary<NSNumber *, NSArray<NSString *> *> *)colours {
  if (![self load]) return nil;
  @try {
    id avatar = (memoji && memoji.length == 0) ? [self spare:nil] : [self spare:memoji ?: _data];    // empty: Apple's plain Memoji
    Class P = NSClassFromString(@"AVTPreset"), C = NSClassFromString(@"AVTColorPreset");
    if (!avatar || !P || !C) return nil;
    for (NSNumber *category in parts) {
      id preset = SEND(id, long, id)((id)P, NSSelectorFromString(@"presetWithCategory:identifier:"), category.longValue, parts[category]);
      if (!preset) { [self note:[NSString stringWithFormat:@"dress: no %@ in %@", parts[category], category]]; return nil; }
      SEND(void, id, long)(avatar, NSSelectorFromString(@"setPreset:forCategory:"), preset, category.longValue);
    }
    for (NSNumber *category in colours) {
      NSArray<NSString *> *names = colours[category];
      for (NSUInteger i = 0; i < names.count; i++) {
        id colour = SEND(id, id, long)((id)C, NSSelectorFromString(@"colorPresetWithName:category:"), names[i], category.longValue);
        if (colour) SEND(void, id, long, unsigned long)(avatar, NSSelectorFromString(@"setColorPreset:forCategory:colorIndex:"), colour, category.longValue, i);
      }
    }
    return SEND(id)(avatar, NSSelectorFromString(@"dataRepresentation"));
  } @catch (NSException *e) {
    [self note:[NSString stringWithFormat:@"dress: %@", e.reason]];
    return nil;
  }
}

- (NSString *)part:(long)category of:(NSData *)memoji {
  if (![self load]) return nil;
  @try {
    id preset = SEND(id, long)([self spare:memoji ?: _data], NSSelectorFromString(@"presetForCategory:"), category);
    return [preset valueForKey:@"identifier"];
  } @catch (NSException *e) { return nil; }
}

- (void)still:(NSString *)name side:(double)side done:(void (^)(UIImage *))done { [self still:name of:_data side:side done:done]; }

- (void)still:(NSString *)name of:(NSData *)memoji side:(double)side done:(void (^)(UIImage *))done {
  NSUserDefaults *kept = NSUserDefaults.standardUserDefaults;
  __block BOOL answered = NO;
  void (^answer)(id) = ^(id image) {
    dispatch_async(dispatch_get_main_queue(), ^{
      if (answered) return;
      answered = YES;
      [kept setBool:NO forKey:@"still.busy.3"];
      id one = [image isKindOfClass:NSArray.class] ? [image firstObject] : image;
      if (one && CFGetTypeID((__bridge CFTypeRef)one) == CGImageGetTypeID()) one = [UIImage imageWithCGImage:(__bridge CGImageRef)one];
      UIImage *cut = [one isKindOfClass:UIImage.class] ? [self trim:one side:side] : nil;
      [self note:[NSString stringWithFormat:@"still %@: %@ %@", name, cut ? @"made" : @"NONE from", one ? NSStringFromClass([one class]) : @"nothing"]];
      done(cut);
    });
  };
  if (!_avatar) { answer(nil); return; }
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ answer(nil); });
  [kept setBool:YES forKey:@"still.busy.3"]; [kept synchronize];
  @try {
    id config = _configs[name];
    Class generator = NSClassFromString(@"AVTStickerGenerator");
    SEL make = NSSelectorFromString(@"stickerImageWithConfiguration:completionHandler:");
    if (config && _route == 0 && [generator instancesRespondToSelector:make]) {
      id copy = [self spare:memoji];
      if (!copy) { answer(nil); return; }
      id g = SEND(id, id)([generator alloc], NSSelectorFromString(@"initWithAvatar:"), copy);
      [_keep addObject:g];
      if (_keep.count > 3) [_keep removeObjectAtIndex:0];
      SEL large = NSSelectorFromString(@"stickerImageWithConfiguration:options:completionHandler:");
      id options = side > 600 && [g respondsToSelector:large] ? [NSClassFromString(@"AVTStickerGeneratorOptions") new] : nil;
      if (options) {                                                            // the engine draws it this big, nothing is stretched
        [options setValue:@(side / 2) forKey:@"size"];
        [options setValue:@2 forKey:@"scaleFactor"];
        SEND(void, id, id, id)(g, large, config, options, ^(id image) { answer(image); });
      } else SEND(void, id, id)(g, make, config, ^(id image) { answer(image); });
      return;
    }
    if (memoji != _data && ![memoji isEqual:_data]) { answer(nil); return; }     // only the one on screen can be made the other way
    SEL snap = NSSelectorFromString(@"snapshotWithSize:");                      // whatever is on screen now
    answer([_view respondsToSelector:snap] ? SEND(id, CGSize)(_view, snap, CGSizeMake(400, 400)) : nil);
  } @catch (NSException *e) { [self note:[@"still: " stringByAppendingString:e.description]]; answer(nil); }
}

/// Cuts the empty edges off and centres what is left in a square.
- (UIImage *)trim:(UIImage *)image side:(double)side {
  if (!image.CGImage) {                           // drawn by Core Image: make it plain first
    UIGraphicsImageRendererFormat *plain = [UIGraphicsImageRendererFormat new];
    plain.scale = 1; plain.opaque = NO;
    UIImage *from = image;
    image = [[[UIGraphicsImageRenderer alloc] initWithSize:from.size format:plain] imageWithActions:^(UIGraphicsImageRendererContext *x) { [from drawAtPoint:CGPointZero]; }];
  }
  CGImageRef cg = image.CGImage;
  if (!cg) return nil;
  size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
  NSMutableData *bits = [NSMutableData dataWithLength:w * h];
  CGContextRef c = CGBitmapContextCreate(bits.mutableBytes, w, h, 8, w, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
  if (!c) return nil;
  CGContextDrawImage(c, CGRectMake(0, 0, w, h), cg);
  CGContextRelease(c);
  const uint8_t *p = bits.bytes;
  size_t x0 = w, x1 = 0, y0 = h, y1 = 0;
  for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) if (p[y * w + x] > 12) { x0 = MIN(x0, x); x1 = MAX(x1, x); y0 = MIN(y0, y); y1 = MAX(y1, y); }
  if (x1 <= x0 || y1 <= y0) return nil;
  CGImageRef part = CGImageCreateWithImageInRect(cg, CGRectMake(x0, y0, x1 - x0 + 1, y1 - y0 + 1));
  double pw = x1 - x0 + 1, ph = y1 - y0 + 1, k = side / MAX(pw, ph);
  UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat new];
  f.scale = 1; f.opaque = NO;
  UIImage *out = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:f] imageWithActions:^(UIGraphicsImageRendererContext *x) {
    [[UIImage imageWithCGImage:part] drawInRect:CGRectMake((side - pw * k) / 2, (side - ph * k) / 2, pw * k, ph * k)];
  }];
  CGImageRelease(part);
  return out;
}

#pragma mark Editor

- (UIViewController *)editorFor:(NSData *)memoji done:(void (^)(NSData *))done {
  if (![self load]) return nil;
  @try {
    Class editor = [self class:@"AVTAvatarEditorViewController" plus:@"viewControllerForCreatingAvatarInStore:"];
    if (!editor) return nil;
    _store = [OwnStore new];
    __weak Engine *weak = self;
    _store.note = ^(NSString *s) { [weak note:s]; };
    Protocol *p = objc_getProtocol("AVTAvatarStore");
    if (p) class_addProtocol(OwnStore.class, p);
    id store = _store;
    Class wrapper = NSClassFromString(@"AVTAvatarStore");
    if ([wrapper instancesRespondToSelector:NSSelectorFromString(@"initWithPersistenceAvatarStore:")])
      store = SEND(id, id)([wrapper alloc], NSSelectorFromString(@"initWithPersistenceAvatarStore:"), _store) ?: _store;

    UIViewController *vc = nil;
    Class record = NSClassFromString(@"AVTAvatarRecord");
    if (memoji && [record instancesRespondToSelector:NSSelectorFromString(@"initWithAvatarData:")]
        && [editor respondsToSelector:NSSelectorFromString(@"viewControllerForEditingAvatar:store:")]) {
      id r = SEND(id, id)([record alloc], NSSelectorFromString(@"initWithAvatarData:"), memoji);
      vc = SEND(id, id, id)((id)editor, NSSelectorFromString(@"viewControllerForEditingAvatar:store:"), r, store);
    } else {
      vc = SEND(id, id)((id)editor, NSSelectorFromString(@"viewControllerForCreatingAvatarInStore:"), store);
    }
    if (!vc) { [self note:@"editor: none made"]; return nil; }
    __block NSData *made = nil;
    _store.saved = ^(NSData *d) { made = d; };
    _editorDone = ^(NSData *d) { done(d ?: made); };
    if ([self can:vc do:@"setDelegate:"]) SEND(void, id)(vc, NSSelectorFromString(@"setDelegate:"), self);
    [self note:@"editor opened"];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalInPresentation = YES;
    return nav;
  } @catch (NSException *e) { [self note:[@"editor: " stringByAppendingString:e.description]]; return nil; }
}

- (void)avatarEditorViewController:(UIViewController *)vc didFinishWithAvatarRecord:(id)record {
  NSData *d = [record respondsToSelector:NSSelectorFromString(@"avatarData")] ? [record valueForKey:@"avatarData"] : nil;
  [self note:[NSString stringWithFormat:@"editor finished, %lu bytes", (unsigned long)d.length]];
  [self closeEditor:vc with:d];
}
- (void)avatarEditorViewControllerDidCancel:(UIViewController *)vc { [self note:@"editor cancelled"]; [self closeEditor:vc with:nil]; }
- (void)closeEditor:(UIViewController *)vc with:(NSData *)d {
  void (^done)(NSData *) = _editorDone;
  _editorDone = nil;
  [vc.navigationController ?: vc dismissViewControllerAnimated:YES completion:^{ if (done) done(d); }];
}
@end

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Talks to the system's own Memoji engine. Every call is checked first and written to `report`,
/// because these frameworks are private and can change with any iOS update.
@interface Engine : NSObject
@property (class, readonly) Engine *shared;
@property (readonly) BOOL ready;
@property (readonly) NSString *report;
/// The view that draws the live Memoji.
@property (readonly, nullable) UIView *view;
/// Names the engine knows for its built-in reactions, and their localized titles.
@property (readonly) NSArray<NSString *> *reactions;
- (NSString *)titleForReaction:(NSString *)name;

/// One more live face, for a friend's Memoji. It has its own view, and must be closed.
- (instancetype)initAsGuest;
- (void)close;
/// The recipe of the Memoji on screen, a few thousand bytes. Nil for the sample.
@property (readonly, nullable) NSData *recipe;
/// Whether this iPhone can open a recipe that came from somebody else.
- (BOOL)accepts:(NSData *)recipe NS_SWIFT_NAME(accepts(_:));

- (BOOL)load;
/// Adds a line to the report.
- (void)note:(NSString *)line;
/// Memoji saved on this iPhone. Empty when iOS does not let this app read them.
- (void)readOwn:(void (^)(NSArray<NSData *> *found))done;
/// The Memoji on the owner's own contact card. iOS asks for permission first.
- (void)readFromMyCard:(void (^)(NSData *_Nullable found))done NS_SWIFT_NAME(readFromMyCard(_:));
- (BOOL)show:(nullable NSData *)memoji;
- (void)react:(NSString *)name;
- (void)followFace:(BOOL)on;
/// Off: nothing is drawn at all. For the other pages and the background.
- (void)setAwake:(BOOL)on;
/// Power saving: calm when left alone, and fewer frames.
@property (nonatomic) BOOL saving;
/// Lively again for a while, after a touch.
- (void)stir;
/// One picture of the Memoji on screen, cut to its edges, making the reaction with this name.
/// Nil when the engine cannot make it. Answers on the main queue.
- (void)still:(NSString *)name side:(double)side done:(void (^)(UIImage *_Nullable picture))done NS_SWIFT_NAME(still(_:side:done:));
/// The same of another Memoji, which does not have to be on screen.
- (void)still:(NSString *)name of:(nullable NSData *)memoji side:(double)side done:(void (^)(UIImage *_Nullable picture))done NS_SWIFT_NAME(still(_:of:side:done:));
/// Apple's own Memoji editor, saving into this app only.
- (nullable UIViewController *)editorFor:(nullable NSData *)memoji done:(void (^)(NSData *_Nullable made))done;
@end

NS_ASSUME_NONNULL_END

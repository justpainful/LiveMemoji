#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Turns a Memoji into one .glb file for the computer: the engine's own shape, smoothed, with its own colours
/// painted onto pictures by the engine itself, and the face movements kept as shape keys.
@interface Model3D : NSObject
/// Answers on the main queue. `recipe` nil is the sample.
+ (void)makeFrom:(nullable NSData *)recipe note:(void (^)(NSString *line))note done:(void (^)(NSData *_Nullable glb))done
    NS_SWIFT_NAME(make(from:note:done:));
@end

NS_ASSUME_NONNULL_END

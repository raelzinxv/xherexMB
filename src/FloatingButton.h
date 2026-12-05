#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface FloatingButton : UIView <UIGestureRecognizerDelegate>

+ (instancetype)sharedInstance;
- (void)showInWindow:(UIWindow*)window;
- (void)setActionBlock:(void (^ _Nullable)(void))block;
- (void)remove;

@end

NS_ASSUME_NONNULL_END

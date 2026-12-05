#import "FloatingButton.h"
#import <QuartzCore/QuartzCore.h>

@interface FloatingButton ()
@property (nonatomic, copy) void (^ _Nullable actionBlock)(void);
@property (nonatomic, strong) UIButton* button;
@property (nonatomic, strong) UIPanGestureRecognizer* panGesture;
@property (nonatomic, assign) CGPoint initialTouchPoint;
@property (nonatomic, weak) UIWindow* hostWindow;
@end

@implementation FloatingButton

+ (instancetype)sharedInstance {
    static FloatingButton* instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[FloatingButton alloc] initWithFrame:CGRectZero];
    });
    return instance;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:CGRectMake(0, 0, 64, 64)];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        self.userInteractionEnabled = YES;
        
        _button = [UIButton buttonWithType:UIButtonTypeCustom];
        _button.frame = self.bounds;
        _button.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _button.layer.cornerRadius = 32;
        _button.layer.masksToBounds = YES;
        _button.layer.borderWidth = 2;
        _button.layer.borderColor = [[UIColor whiteColor] CGColor];
        _button.layer.shadowColor = [[UIColor blackColor] CGColor];
        _button.layer.shadowOffset = CGSizeMake(0, 3);
        _button.layer.shadowOpacity = 0.5;
        _button.layer.shadowRadius = 4;
        _button.userInteractionEnabled = YES;
        
        // Gradiente
        CAGradientLayer* gradient = [CAGradientLayer layer];
        gradient.frame = _button.bounds;
        gradient.colors = @[
            (id)[UIColor colorWithRed:1.0 green:0.2 blue:0.2 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:1.0 green:0.5 blue:0.0 alpha:1.0].CGColor
        ];
        gradient.startPoint = CGPointMake(0, 0);
        gradient.endPoint = CGPointMake(1, 1);
        gradient.cornerRadius = 32;
        [_button.layer insertSublayer:gradient atIndex:0];
        
        // Ícone
        UILabel* label = [[UILabel alloc] initWithFrame:_button.bounds];
        label.text = @"⚡";
        label.font = [UIFont boldSystemFontOfSize:28];
        label.textColor = [UIColor whiteColor];
        label.textAlignment = NSTextAlignmentCenter;
        label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        label.userInteractionEnabled = NO;
        [_button addSubview:label];
        
        [_button addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_button];
        
        // Pan gesture para arrastar
        _panGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        _panGesture.delegate = self;
        _panGesture.maximumNumberOfTouches = 1;
        [self addGestureRecognizer:_panGesture];
        
        // Posição inicial
        CGRect screenBounds = [UIScreen mainScreen].bounds;
        self.frame = CGRectMake(screenBounds.size.width - 84,
                                screenBounds.size.height - 180,
                                64, 64);
    }
    return self;
}

- (void)showInWindow:(UIWindow*)window {
    if (!window) return;
    _hostWindow = window;
    [window addSubview:self];
    
    // Animação de entrada
    self.transform = CGAffineTransformMakeScale(0.1, 0.1);
    self.alpha = 0;
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.8 options:0 animations:^{
        self.transform = CGAffineTransformIdentity;
        self.alpha = 1;
    } completion:nil];
}

- (void)setActionBlock:(void (^ _Nullable)(void))block {
    _actionBlock = [block copy];
}

- (void)buttonTapped:(UIButton*)sender {
    // Feedback visual
    [UIView animateWithDuration:0.08 animations:^{
        sender.transform = CGAffineTransformMakeScale(0.85, 0.85);
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.08 animations:^{
            sender.transform = CGAffineTransformIdentity;
        }];
    }];
    
    if (_actionBlock) _actionBlock();
}

- (void)handlePan:(UIPanGestureRecognizer*)gesture {
    CGPoint translation = [gesture translationInView:self.superview];
    
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            _initialTouchPoint = self.center;
            break;
        case UIGestureRecognizerStateChanged: {
            CGPoint newCenter = CGPointMake(_initialTouchPoint.x + translation.x,
                                            _initialTouchPoint.y + translation.y);
            CGFloat margin = 40;
            CGFloat maxX = [UIScreen mainScreen].bounds.size.width - margin;
            CGFloat maxY = [UIScreen mainScreen].bounds.size.height - margin;
            newCenter.x = fmaxf(margin, fminf(newCenter.x, maxX));
            newCenter.y = fmaxf(margin, fminf(newCenter.y, maxY));
            self.center = newCenter;
            break;
        }
        default:
            break;
    }
}

- (void)remove {
    [UIView animateWithDuration:0.2 animations:^{
        self.transform = CGAffineTransformMakeScale(0.1, 0.1);
        self.alpha = 0;
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
    }];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer*)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer*)otherGestureRecognizer {
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer*)gestureRecognizer shouldReceiveTouch:(UITouch*)touch {
    if (touch.view == _button || [touch.view isDescendantOfView:_button]) {
        return NO;
    }
    return YES;
}

@end

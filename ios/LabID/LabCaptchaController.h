#import <UIKit/UIKit.h>

@interface LabCaptchaController : UIViewController
- (instancetype)initWithURL:(NSURL *)url completion:(void (^)(NSString *token, NSString *error))completion;
- (void)cancel;
- (void)expire;
@end

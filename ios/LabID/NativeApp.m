#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <CoreImage/CoreImage.h>
#import "LabCore.h"
#import "LabUI.h"
#import "LabNativeID.h"
#import "LabAutoReply.h"
#import "LabOptions.h"
#import "LabPolicy.h"
#import "LabLoginFlow.h"
#import "LabPhoneFlow.h"
#import "LabPhotoReturn.h"
#import "LabCaptchaController.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>
static UIColor *BG(void){return UIColor.blackColor;}
static UIColor *Mint(void){return [UIColor colorWithRed:162/255.0 green:246/255.0 blue:210/255.0 alpha:1];}
@interface NativeController : UIViewController <WKScriptMessageHandler,WKNavigationDelegate,UITextFieldDelegate,UIGestureRecognizerDelegate>
@property(nonatomic,strong) LabCore *core;
@property(nonatomic,strong) WKWebView *web;
@property(nonatomic,strong) UIStackView *form;
@property(nonatomic,strong) NSLayoutConstraint *authTop;
@property(nonatomic,strong) UIActivityIndicatorView *loading;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) UITextField *field;
@property(nonatomic,strong) UIButton *submit,*back;
@property(nonatomic,strong) UIView *privacy;
@property(nonatomic,strong) UIButton *privacyUnlock;
@property(nonatomic) BOOL needsInitialUnlock;
@property(nonatomic) BOOL requiresUnlock,unlockApproved,unlockAttempted;
@property(nonatomic,strong) LAContext *unlockContext;
@property(nonatomic) NSUInteger lockGeneration;
@property(nonatomic) NSTimeInterval backgroundAt;
@property(nonatomic,strong) NSDate *authUntil,*resendAt;
@property(nonatomic,strong) LabPhoneAttempt *phoneAttempt;
@property(nonatomic,strong) LabCaptchaController *captcha;
@property(nonatomic,copy) NSString *authPhone;
- (void)sendCodeRequest:(NSDictionary *)payload attempt:(LabPhoneAttempt *)attempt;
- (void)finishAuth:(NSDictionary *)result error:(NSString *)error;
@property(nonatomic,copy) NSString *stage,*authToken,*challenge,*qrTrack;
@property(nonatomic,strong) NSURL *qrLink,*pendingReturnURL;
@property(nonatomic,strong) NSDate *pendingReturnUntil,*inspectedPhotoUntil;
@property(nonatomic) BOOL pendingReturnDocuments,returnCallback,returnProbing;
@property(nonatomic) NSUInteger returnGeneration,photoPageGeneration,interruptedPhotoPage;
@property(nonatomic,copy) NSString *photoPageStatus,*photoWarning;
@property(nonatomic,copy) void (^returnStep)(NativeController *);
- (BOOL)resumeReturn:(BOOL)inspect;
- (void)finishPhotoWait:(NSDate *)until;
- (void)observePhoto:(NSString *)status saved:(BOOL)saved;
@property(nonatomic,strong) NSTimer *qrTimer,*resendTimer;
@property(nonatomic,strong) UIButton *resendButton;
- (void)updateResendButton;
- (void)stopResendTimer;
@property(nonatomic,strong) UIScrollView *authScroll;
@property(nonatomic,strong) UIView *notice;
@property(nonatomic,strong) UIScreenEdgePanGestureRecognizer *edgeBack;
@property(nonatomic,strong) LabSettingsController *settings;
@property(nonatomic,strong) LabNativeIDController *nativeCard;
@property(nonatomic,strong) LabAutoReply *autoReply;
@property(nonatomic) BOOL entryPending,temporaryOriginal;
@property(nonatomic,copy) NSString *pendingDocument,*currentOriginalPath;
@property(nonatomic) NSUInteger originalGeneration;
@property(nonatomic,copy) NSString *activePage;
- (void)showNative;
- (void)showNativeReady;
- (void)openOriginal:(NSString *)path;
- (void)options:(NSString *)kind;
@property(nonatomic) BOOL canGoBack,unlockBusy;
@property(nonatomic) NSInteger codeLength;
- (void)menu;
- (void)logoutPrompt;
- (void)checkBiometry;
- (void)exportReport;
- (UIViewController *)presenter;
- (void)toast:(NSString *)text;
@property(nonatomic) BOOL busy;
@property(nonatomic) LabQRLoginFlow qrFlow;
@property(nonatomic) UIBackgroundTaskIdentifier authBackgroundTask;
@property(nonatomic) NSUInteger authBackgroundRevision;
@property(nonatomic) BOOL authNeedsOpenID;
- (BOOL)beginAuthBackground;
- (void)armAuthBackgroundDeadline;
@property(nonatomic) BOOL authBackgroundArmed;
- (void)endAuthBackground;
- (void)expireAuthBackground:(NSString *)cause;
@property(nonatomic,copy) NSString *authBackgroundStopCause;
@property(nonatomic,strong) UIAlertController *deleteConsent;
@property(nonatomic,strong) NSNumber *deleteConsentID;
@property(nonatomic,copy) NSString *deleteConsentPage;
@property(nonatomic,copy) void(^deleteConsentReply)(BOOL);
@property(nonatomic) NSTimeInterval deleteConsentBegan;
@property(nonatomic) NSUInteger deleteConsentRevision;
- (void)confirmProfileDeletion:(NSNumber *)identifier page:(NSString *)page reply:(void(^)(BOOL))reply;
- (void)finishDeleteConsent:(BOOL)allowed;
- (void)showQRRecovery;
- (void)receiveURL:(NSURL *)url;
@end
@implementation NativeController
- (UIButton *)button:(NSString *)text action:(SEL)action {
 BOOL primary=action==@selector(submitLogin)||action==@selector(openQR)||action==@selector(openID)||action==@selector(unlock);
 UIButtonConfiguration *style=[UIButtonConfiguration filledButtonConfiguration];
 style.title=text;style.titleAlignment=UIButtonConfigurationTitleAlignmentCenter;
 style.titleLineBreakMode=NSLineBreakByWordWrapping;style.cornerStyle=UIButtonConfigurationCornerStyleCapsule;
 style.baseBackgroundColor=primary?Mint():[UIColor colorWithRed:24/255.0 green:27/255.0 blue:26/255.0 alpha:1];
 style.baseForegroundColor=primary?[UIColor colorWithRed:6/255.0 green:36/255.0 blue:27/255.0 alpha:1]:Mint();
 style.contentInsets=NSDirectionalEdgeInsetsMake(13,18,13,18);
 if(action==@selector(startQR)){style.image=[UIImage systemImageNamed:@"qrcode"];style.imagePadding=10;}
 UIButton *button=[UIButton buttonWithConfiguration:style primaryAction:nil];
 button.titleLabel.numberOfLines=0;button.titleLabel.adjustsFontForContentSizeCategory=YES;
 NSLayoutConstraint *height=[button.heightAnchor constraintGreaterThanOrEqualToConstant:52];
 height.priority=999;height.active=YES;
 [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
 return button;
}
- (UILabel *)label:(NSString *)text size:(CGFloat)size {
 UILabel *label=[UILabel new];label.text=text;
 label.textColor=size>=24?UIColor.labelColor:UIColor.secondaryLabelColor;
 UIFontTextStyle style=size>=30?UIFontTextStyleLargeTitle:size>=24?UIFontTextStyleTitle1:size>=17?UIFontTextStyleBody:UIFontTextStyleSubheadline;
 UIFont *base=[UIFont systemFontOfSize:size weight:size>=24?UIFontWeightBold:UIFontWeightRegular];
 label.font=[[UIFontMetrics metricsForTextStyle:style]scaledFontForFont:base];
 label.adjustsFontForContentSizeCategory=YES;label.numberOfLines=0;label.textAlignment=NSTextAlignmentCenter;
 if(size>=24)label.accessibilityTraits|=UIAccessibilityTraitHeader;
 return label;
}
- (UILabel *)loginHeading:(NSString *)text {
 UILabel *heading=[self label:text size:32];heading.textAlignment=NSTextAlignmentNatural;
 [self.form addArrangedSubview:heading];[self.form setCustomSpacing:10 afterView:heading];
 return heading;
}
- (UIView *)loginPrivacyCaption {
 UIImageView *lock=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"lock"]];
 lock.tintColor=UIColor.secondaryLabelColor;lock.isAccessibilityElement=NO;
 lock.preferredSymbolConfiguration=[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote];
 [lock setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
 [lock setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
 UILabel *caption=[self label:@"Вход сохранится на этом устройстве" size:14];
 caption.textAlignment=NSTextAlignmentNatural;
 UIStackView *row=[[UIStackView alloc]initWithArrangedSubviews:@[lock,caption]];
 row.alignment=UIStackViewAlignmentCenter;row.spacing=7;
 UIStackView *container=[[UIStackView alloc]initWithArrangedSubviews:@[row]];
 container.axis=UILayoutConstraintAxisVertical;container.alignment=UIStackViewAlignmentCenter;
 return container;
}
- (void)installWeb:(WKWebViewConfiguration *)c {
 BOOL hidden=self.web?self.web.hidden:YES;
 BOOL back=self.edgeBack.enabled;
 self.web.navigationDelegate=nil;[self.web stopLoading];[self.web removeFromSuperview];
 self.web=[[WKWebView alloc]initWithFrame:CGRectZero configuration:c];self.web.navigationDelegate=self;self.web.translatesAutoresizingMaskIntoConstraints=NO;self.web.opaque=NO;self.web.backgroundColor=BG();self.web.scrollView.backgroundColor=BG();self.web.scrollView.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;self.web.hidden=hidden;self.web.allowsBackForwardNavigationGestures=NO;UIRefreshControl *refresh=[UIRefreshControl new];refresh.tintColor=Mint();[refresh addTarget:self action:@selector(refreshOriginal) forControlEvents:UIControlEventValueChanged];self.web.scrollView.refreshControl=refresh;self.web.scrollView.alwaysBounceVertical=YES;[self.view insertSubview:self.web atIndex:0];
 self.edgeBack=[[UIScreenEdgePanGestureRecognizer alloc]initWithTarget:self action:@selector(edgePan:)];self.edgeBack.edges=UIRectEdgeLeft;self.edgeBack.delegate=self;self.edgeBack.enabled=back;[self.web addGestureRecognizer:self.edgeBack];[self.web.scrollView.panGestureRecognizer requireGestureRecognizerToFail:self.edgeBack];
 [NSLayoutConstraint activateConstraints:@[[self.web.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],[self.web.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],[self.web.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],[self.web.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor]]];
}
- (void)viewDidLoad {
 [super viewDidLoad];self.authBackgroundTask=UIBackgroundTaskInvalid;self.core=[LabCore new];self.autoReply=[[LabAutoReply alloc]initWithCore:self.core];self.entryPending=YES;self.view.backgroundColor=BG();self.view.tintColor=Mint();self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
 WKWebViewConfiguration *c=[WKWebViewConfiguration new];c.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;[c.userContentController addScriptMessageHandler:self name:@"lab"];
 NSString *js=[NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"native-bridge" withExtension:@"js"] encoding:NSUTF8StringEncoding error:nil];[c.userContentController addUserScript:[[WKUserScript alloc]initWithSource:js injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
 [self installWeb:c];
 self.authScroll=[UIScrollView new];self.authScroll.translatesAutoresizingMaskIntoConstraints=NO;self.authScroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeInteractive;self.authScroll.showsVerticalScrollIndicator=NO;[self.view addSubview:self.authScroll];
 UIView *content=[UIView new];content.translatesAutoresizingMaskIntoConstraints=NO;[self.authScroll addSubview:content];self.form=[UIStackView new];self.form.axis=UILayoutConstraintAxisVertical;self.form.spacing=12;self.form.translatesAutoresizingMaskIntoConstraints=NO;[content addSubview:self.form];
 [NSLayoutConstraint activateConstraints:@[[self.authScroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],[self.authScroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],[self.authScroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],[self.authScroll.bottomAnchor constraintLessThanOrEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-8],[content.topAnchor constraintEqualToAnchor:self.authScroll.contentLayoutGuide.topAnchor],[content.bottomAnchor constraintEqualToAnchor:self.authScroll.contentLayoutGuide.bottomAnchor],[content.leadingAnchor constraintEqualToAnchor:self.authScroll.contentLayoutGuide.leadingAnchor],[content.trailingAnchor constraintEqualToAnchor:self.authScroll.contentLayoutGuide.trailingAnchor],[content.widthAnchor constraintEqualToAnchor:self.authScroll.frameLayoutGuide.widthAnchor],[content.heightAnchor constraintGreaterThanOrEqualToAnchor:self.authScroll.frameLayoutGuide.heightAnchor],[self.form.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],[self.form.topAnchor constraintGreaterThanOrEqualToAnchor:content.topAnchor constant:28],[self.form.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-28],[self.form.leadingAnchor constraintGreaterThanOrEqualToAnchor:content.leadingAnchor constant:20],[self.form.trailingAnchor constraintLessThanOrEqualToAnchor:content.trailingAnchor constant:-20],[self.form.widthAnchor constraintLessThanOrEqualToConstant:440]]];
 self.authTop=[self.form.topAnchor constraintEqualToAnchor:content.topAnchor constant:28];
 self.authTop.priority=UILayoutPriorityDefaultHigh;self.authTop.active=YES;
 NSLayoutConstraint *contentHeight=[content.heightAnchor constraintEqualToAnchor:self.authScroll.frameLayoutGuide.heightAnchor];contentHeight.priority=UILayoutPriorityDefaultLow;contentHeight.active=YES;NSLayoutConstraint *scrollBottom=[self.authScroll.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor];scrollBottom.priority=999;scrollBottom.active=YES;NSLayoutConstraint *formWidth=[self.form.widthAnchor constraintEqualToAnchor:content.widthAnchor constant:-40];formWidth.priority=999;formWidth.active=YES;
 NSNotificationCenter *n=NSNotificationCenter.defaultCenter;[n addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];[n addObserver:self selector:@selector(resign) name:UIApplicationWillResignActiveNotification object:nil];[n addObserver:self selector:@selector(background) name:UIApplicationDidEnterBackgroundNotification object:nil];[n addObserver:self selector:@selector(active) name:UIApplicationDidBecomeActiveNotification object:nil];[self loginForm:[self.core hasLogin]?@"restore":@"phone"];self.needsInitialUnlock=[self.core hasLogin];self.requiresUnlock=self.needsInitialUnlock;
}
- (UIStatusBarStyle)preferredStatusBarStyle{return UIStatusBarStyleLightContent;}
- (void)viewWillDisappear:(BOOL)animated {
 [super viewWillDisappear:animated];[self stopResendTimer];
 [self finishDeleteConsent:NO];[self.core cancelBiometry];
}
- (void)viewDidAppear:(BOOL)animated{[super viewDidAppear:animated];[self updateResendButton];if(self.needsInitialUnlock){self.needsInitialUnlock=NO;[self resign];if(!self.unlockAttempted)[self unlock];}}
- (UIViewController *)presenter{UIViewController *vc=self.tabBarController?:self.view.window.rootViewController;if([vc isKindOfClass:UITabBarController.class])vc=[(UITabBarController*)vc selectedViewController];if([vc isKindOfClass:UINavigationController.class])vc=[(UINavigationController*)vc topViewController];return vc?:self;}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer{return (self.canGoBack||self.temporaryOriginal)&&!self.web.hidden&&!self.privacy.superview&&self.tabBarController.selectedIndex==0;}
- (void)edgePan:(UIScreenEdgePanGestureRecognizer *)gesture {
 CGFloat x=MAX(0,[gesture translationInView:self.web].x),width=self.web.bounds.size.width;
 if(gesture.state==UIGestureRecognizerStateChanged){self.web.transform=CGAffineTransformMakeTranslation(MIN(x,width)*0.35,0);return;}
 if(gesture.state==UIGestureRecognizerStateEnded||gesture.state==UIGestureRecognizerStateCancelled){BOOL back=gesture.state==UIGestureRecognizerStateEnded&&(x>width*0.22||[gesture velocityInView:self.web].x>550);if(back){[[UISelectionFeedbackGenerator new]selectionChanged];[self goBack];}[UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{self.web.transform=CGAffineTransformIdentity;} completion:nil];}
}
- (BOOL)accessibilityBack{if(!self.canGoBack&&!self.temporaryOriginal)return NO;[self goBack];return YES;}
- (void)toast:(NSString *)text {
 if(self.privacy.superview||self.requiresUnlock||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
 [self.notice removeFromSuperview];UIWindow *window=self.tabBarController.view.window?:self.view.window;if(!window)return;
 UIVisualEffectView *card=[[UIVisualEffectView alloc]initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];card.translatesAutoresizingMaskIntoConstraints=NO;card.layer.cornerRadius=20;card.clipsToBounds=YES;
 UILabel *label=[self label:text size:14];label.textAlignment=NSTextAlignmentLeft;label.numberOfLines=3;label.textColor=UIColor.labelColor;label.translatesAutoresizingMaskIntoConstraints=NO;[card.contentView addSubview:label];[window addSubview:card];[NSLayoutConstraint activateConstraints:@[[card.leadingAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.leadingAnchor constant:18],[card.trailingAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.trailingAnchor constant:-18],[card.bottomAnchor constraintEqualToAnchor:window.safeAreaLayoutGuide.bottomAnchor constant:-68],[label.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:18],[label.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-18],[label.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:16],[label.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-16]]];[card addGestureRecognizer:[[UITapGestureRecognizer alloc]initWithTarget:self action:@selector(menu)]];card.accessibilityLabel=[text stringByAppendingString:@" Открыть настройки"];card.accessibilityTraits=UIAccessibilityTraitButton;self.notice=card;dispatch_after(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC),dispatch_get_main_queue(),^{[card removeFromSuperview];});UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,text);
}
- (void)keyboard:(NSNotification *)notification {
 if(self.form.hidden||!self.field.isFirstResponder)return;
 dispatch_async(dispatch_get_main_queue(),^{
  if(self.form.hidden||!self.field.isFirstResponder)return;
  [self.view layoutIfNeeded];
  CGRect rect=[self.field convertRect:self.field.bounds toView:self.authScroll];
  if(self.submit){
   CGRect both=CGRectUnion(rect,[self.submit convertRect:self.submit.bounds toView:self.authScroll]);
   if(CGRectGetHeight(both)+24<CGRectGetHeight(self.authScroll.bounds))rect=both;
  }
  [self.authScroll scrollRectToVisible:CGRectInset(rect,0,-12) animated:!UIAccessibilityIsReduceMotionEnabled()];
 });
}
- (void)clearForm {
 [self stopResendTimer];self.resendButton=nil;
 [self.field resignFirstResponder];self.field.text=@"";self.field=nil;self.submit=nil;self.status=nil;
 [self.loading stopAnimating];self.loading=nil;
 for(UIView *v in self.form.arrangedSubviews){[self.form removeArrangedSubview:v];[v removeFromSuperview];}
 self.authScroll.contentOffset=CGPointZero;self.authTop.constant=28;
}
- (void)loginForm:(NSString *)stage {
 self.stage=stage;self.web.hidden=YES;self.form.hidden=NO;self.authScroll.hidden=NO;[self clearForm];
 BOOL phone=[stage isEqual:@"phone"],code=[stage isEqual:@"code"],password=[stage isEqual:@"password"];
 if([stage isEqual:@"restore"]){
  self.loading=[[UIActivityIndicatorView alloc]initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
  self.loading.hidesWhenStopped=YES;[self.loading startAnimating];[self.form addArrangedSubview:self.loading];
  self.status=[self label:@"Открываем Цифровой ID…" size:17];[self.form addArrangedSubview:self.status];
  self.submit=[self button:@"Повторить" action:@selector(openID)];self.submit.hidden=YES;
  [self.form addArrangedSubview:self.submit];return;
 }
 // The navigation bar already carries the Lab ID monogram.
 if(phone)self.authTop.constant=48;
 UILabel *heading=[self loginHeading:password?@"Пароль MAX":code?@"Код подтверждения":@"Вход в MAX"];
 NSString *hint=phone?@"Введите номер телефона, к которому привязан ваш аккаунт MAX.":
   code?[NSString stringWithFormat:@"Проверьте СМС и сообщения MAX. Введите %ld-значный код.",(long)self.codeLength]:
   @"Для этого аккаунта включена двухфакторная аутентификация. Введите пароль.";
 UILabel *description=[self label:hint size:17];description.textAlignment=NSTextAlignmentNatural;
 [self.form addArrangedSubview:description];[self.form setCustomSpacing:phone?34:24 afterView:description];
 UITextField *field=[UITextField new];self.field=field;field.delegate=self;
 field.textColor=UIColor.labelColor;field.backgroundColor=UIColor.secondarySystemBackgroundColor;
 field.layer.cornerRadius=17;field.layer.cornerCurve=kCACornerCurveContinuous;
 field.leftView=[[UIView alloc]initWithFrame:CGRectMake(0,0,17,1)];field.leftViewMode=UITextFieldViewModeAlways;
 field.rightView=[[UIView alloc]initWithFrame:CGRectMake(0,0,12,1)];field.rightViewMode=UITextFieldViewModeAlways;
 field.autocorrectionType=UITextAutocorrectionTypeNo;field.autocapitalizationType=UITextAutocapitalizationTypeNone;
 field.spellCheckingType=UITextSpellCheckingTypeNo;field.smartQuotesType=UITextSmartQuotesTypeNo;field.smartDashesType=UITextSmartDashesTypeNo;
 field.font=[UIFont preferredFontForTextStyle:UIFontTextStyleTitle3];field.adjustsFontForContentSizeCategory=YES;
 field.keyboardType=password?UIKeyboardTypeDefault:code?UIKeyboardTypeNumberPad:UIKeyboardTypePhonePad;
 field.returnKeyType=UIReturnKeyGo;field.secureTextEntry=password;
 field.textContentType=code?UITextContentTypeOneTimeCode:password?UITextContentTypePassword:UITextContentTypeTelephoneNumber;
 field.accessibilityLabel=phone?@"Номер телефона MAX, код страны плюс семь":code?@"Код подтверждения":@"Пароль MAX";
 field.accessibilityIdentifier=[@"login." stringByAppendingString:stage];
 if(phone){
  field.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;
  field.textAlignment=NSTextAlignmentLeft;
  field.accessibilityHint=@"Введите десять цифр без кода страны.";
  [self updatePhonePrefix:field];
 }else field.placeholder=code?@"Код подтверждения":@"Пароль";
 [field.heightAnchor constraintGreaterThanOrEqualToConstant:56].active=YES;
 [self.form addArrangedSubview:field];[self.form setCustomSpacing:16 afterView:field];
 self.submit=[self button:phone?@"Получить код":@"Продолжить" action:@selector(submitLogin)];
 self.submit.accessibilityIdentifier=@"login.continue";[self.form addArrangedSubview:self.submit];
 if(code){
  UIButtonConfiguration *style=[UIButtonConfiguration plainButtonConfiguration];
  style.titleLineBreakMode=NSLineBreakByWordWrapping;style.titleAlignment=UIButtonConfigurationTitleAlignmentCenter;
  self.resendButton=[UIButton buttonWithConfiguration:style primaryAction:nil];
  [self.resendButton addTarget:self action:@selector(resendCode) forControlEvents:UIControlEventTouchUpInside];
  self.resendButton.accessibilityIdentifier=@"login.resend";
  [self.resendButton.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
  [self.form addArrangedSubview:self.resendButton];[self updateResendButton];
 }
 UIButton *alternative=phone?[self button:@"Войти по QR-коду" action:@selector(startQR)]:[self button:@"Другой способ входа" action:@selector(resetLogin)];
 alternative.accessibilityIdentifier=phone?@"login.qr":@"login.back";[self.form addArrangedSubview:alternative];
 self.status=[self label:@"" size:15];self.status.accessibilityIdentifier=@"login.status";[self.form addArrangedSubview:self.status];
 if(phone){[self.form setCustomSpacing:40 afterView:self.status];[self.form addArrangedSubview:[self loginPrivacyCaption]];}
 if(self.view.window&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive){
  UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,heading);
  if(!phone&&!UIAccessibilityIsVoiceOverRunning()&&self.tabBarController.selectedIndex==0&&!self.privacy.superview)[field becomeFirstResponder];
 }
}
- (BOOL)textFieldShouldReturn:(UITextField *)field {
 if(field==self.field&&!self.busy)[self submitLogin];
 return NO;
}
- (void)showError:(NSString *)error{NSDictionary *m=@{@"id_page_unavailable":@"Страница MAX сейчас недоступна. Повторите открытие позже.",@"captcha.validation-failed":@"MAX не принял результат проверки. Повторите вход или используйте QR-код.",
 @"captcha_unavailable":@"Проверка VK недоступна. Повторите вход или используйте QR-код.",
 @"captcha_cancelled":@"Проверка отменена. Чтобы продолжить, запросите код ещё раз.",
 @"captcha_expired":@"Время проверки истекло. Запросите код ещё раз.",
 @"phone_code_expired":@"Время входа истекло. Запросите новый код.",
 @"native_auth_connection_changed":@"Соединение с MAX прервалось. Запросите код ещё раз.",@"password2fa.wrong":@"Неверный пароль MAX.",@"invalid_phone":@"Введите 10 цифр номера после +7.",@"already_authenticated":@"Сохранён вход. В меню выберите «Обновить ID» или явно выйдите перед новым входом.",@"storage_failed":@"Защищённые данные недоступны. Повторите запуск после разблокировки телефона.",@"invalid_callback":@"Формат возврата не распознан. Ссылка не отправлена. Скачайте безопасный отчёт в меню.",@"native_photo_not_started":@"Нет активного создания фото. Начните переход из оригинального ID.",@"callback_state_mismatch":@"Возврат не соответствует текущему подключению Госуслуг.",@"biometry_token_not_found":@"Ключ ID недоступен. Используйте ПИН-код в оригинальном ID, затем настройте Face ID.",@"qr_expired":@"QR истёк. Запросите новый.",@"biometry_denied":@"Face ID не подтверждён. Можно повторить проверку.",@"biometry_unavailable":@"Face ID недоступен на этом устройстве. Используйте ПИН-код на странице ID."};NSString *safe=LabSafeError(error);NSDictionary *transport=@{@"invalid_frame":@"Не удалось разобрать ответ MAX. Скачайте отчёт в меню.",@"max_connection_failed":@"Не удалось подключиться к MAX. Проверьте сеть и повторите попытку.",@"max_disconnected":@"Соединение с MAX прервалось. Повторите попытку.",@"max_not_connected":@"Нет соединения с MAX. Повторите попытку.",@"max_timeout":@"MAX не ответил вовремя. Повторите попытку.",@"invalid_qr_response":@"MAX вернул неподдерживаемый формат QR. Скачайте отчёт в меню.",@"auth.code-invalid":@"Неверный код подтверждения.",@"auth.token-expired":@"Сессия MAX истекла. Выйдите через меню и войдите снова.",@"auth.session-revoked":@"Вход отозван в MAX. Выйдите через меню и войдите снова."};NSString *sessionHint=LabSessionMessage(safe);
 if(![self.core hasLogin]&&[@[@"login.token",@"auth.session-revoked",@"auth.token-expired"]containsObject:safe])
  sessionHint=@"MAX не принял подтверждение входа. Начните вход заново.";
 NSString *text=m[safe]?:sessionHint?:transport[safe]?:([safe hasPrefix:@"ERROR_"]?[@"MAX отклонил привязку: "stringByAppendingString:safe]:@"Не удалось завершить действие. Повторите попытку или скачайте отчёт в меню.");self.status.text=text;self.settings.lastError=text;self.settings.navigationController.tabBarItem.badgeValue=@"!";[(LabShellController *)self.tabBarController refreshTabs];[self.core log:@"native.action_failed" fields:@{@"status":@"failed",@"reason":safe}];if(!self.form.hidden){
  self.status.textColor=UIColor.systemOrangeColor;
  if([self.stage isEqual:@"restore"]){[self.loading stopAnimating];self.submit.hidden=NO;}
  if(!self.privacy.superview&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive){
   UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,text);
   [self.view layoutIfNeeded];
   [self.authScroll scrollRectToVisible:[self.status convertRect:self.status.bounds toView:self.authScroll] animated:!UIAccessibilityIsReduceMotionEnabled()];
  }
  return;
 }
 [self toast:text];
}
- (void)updatePhonePrefix:(UITextField *)field {
 // The opening bracket belongs to the hint when empty and to the formatted
 // number when filled. The first digit and the initial caret share one origin.
 BOOL empty=!field.text.length;
 UILabel *prefix=[UILabel new];
 prefix.isAccessibilityElement=NO;prefix.userInteractionEnabled=NO;
 prefix.font=field.font;prefix.adjustsFontForContentSizeCategory=YES;
 NSMutableAttributedString *label=[[NSMutableAttributedString alloc]initWithString:empty?@"\u2003+7  │  (":@"\u2003+7  │  \u200B"
   attributes:@{NSForegroundColorAttributeName:UIColor.labelColor}];
 [label addAttribute:NSForegroundColorAttributeName value:UIColor.separatorColor range:[label.string rangeOfString:@"│"]];
 if(empty)[label addAttribute:NSForegroundColorAttributeName value:UIColor.secondaryLabelColor range:[label.string rangeOfString:@"("]];
 prefix.attributedText=label;[prefix sizeToFit];field.leftView=prefix;
 field.attributedPlaceholder=[[NSAttributedString alloc]initWithString:@"000) 000-00-00"
   attributes:@{NSForegroundColorAttributeName:UIColor.secondaryLabelColor}];
}
- (BOOL)textField:(UITextField *)field shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)replacement {
 if(field!=self.field||![self.stage isEqual:@"phone"])return YES;
 NSString *previous=field.text?:@"";
 NSUInteger caret=0;
 NSString *next=LabPhoneEdit(previous,range,replacement,&caret);
 if(!next)return NO;
 field.text=next;
 if((previous.length==0)!=(next.length==0))[self updatePhonePrefix:field];
 UITextPosition *position=[field positionFromPosition:field.beginningOfDocument offset:(NSInteger)caret];
 if(position)field.selectedTextRange=[field textRangeFromPosition:position toPosition:position];
 return NO;
}
- (void)resetLogin{[self cancelPhoneAttempt];self.authPhone=nil;self.authNeedsOpenID=NO;LabQRCancel(&_qrFlow);[self endAuthBackground];[self hideNative];[self.nativeCard suspend];[self.qrTimer invalidate];self.qrTimer=nil;self.authToken=nil;self.challenge=nil;self.authUntil=nil;self.qrTrack=nil;self.qrLink=nil;self.busy=NO;[self loginForm:[self.core hasLogin]?@"restore":@"phone"];}
- (void)cancelPhoneAttempt {
 [self.phoneAttempt cancel];self.phoneAttempt=nil;
 LabCaptchaController *controller=self.captcha;self.captcha=nil;[controller cancel];
 self.field.enabled=YES;self.submit.enabled=YES;
}
- (BOOL)canContinuePhone {
 return ![self.core hasLogin]&&self.busy&&self.tabBarController.selectedIndex==0&&!self.backgroundAt&&
        !self.privacy.superview&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive;
}
- (void)showCaptcha:(NSURL *)url attempt:(LabPhoneAttempt *)attempt {
 if(![self canContinuePhone]||!self.view.window||self.presentedViewController||attempt.connection!=self.core.activeConnectionID){
  [self finishAuth:nil error:@"captcha_cancelled"];return;
 }
 __weak typeof(self) weak=self;
 NSTimeInterval shown=LabElapsedNow();
 self.captcha=[[LabCaptchaController alloc]initWithURL:url completion:^(NSString *token,NSString *failure){
  NativeController *owner=weak;
  if(owner.phoneAttempt!=attempt)return;
  owner.captcha=nil;
  [owner.core log:@"native.captcha_finished" fields:@{@"status":failure?LabSafeError(failure):@"response_received",
      @"elapsedMs":@((NSUInteger)(MAX(0,LabElapsedNow()-shown)*1000))}];
  if(failure||![owner canContinuePhone]){[owner finishAuth:nil error:failure?:@"captcha_cancelled"];return;}
  if(attempt.connection!=owner.core.activeConnectionID){[owner finishAuth:nil error:@"native_auth_connection_changed"];return;}
  NSDictionary *payload=[attempt retryWithToken:token connection:owner.core.activeConnectionID now:LabElapsedNow()];
  if(!payload){[owner finishAuth:nil error:@"captcha_expired"];return;}
  [owner sendCodeRequest:payload attempt:attempt];
 }];
 if(!self.captcha){[self finishAuth:nil error:@"captcha_unavailable"];return;}
 UINavigationController *screen=[[UINavigationController alloc]initWithRootViewController:self.captcha];
 screen.modalPresentationStyle=UIModalPresentationFullScreen;screen.modalInPresentation=YES;
 [self.core log:@"native.captcha_shown" fields:@{}];
 [self presentViewController:screen animated:NO completion:nil];
}
- (void)requestCaptcha:(NSDictionary *)parameters attempt:(LabPhoneAttempt *)attempt {
 if(![self canContinuePhone]){[self finishAuth:nil error:@"captcha_cancelled"];return;}
 self.status.text=@"Открываем проверку VK…";
 __weak typeof(self) weak=self;
 __weak LabPhoneAttempt *pending=attempt;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  NativeController *owner=weak;
  if(pending&&owner.phoneAttempt==pending&&owner.captcha)[owner.captcha expire];
 });
 [self.core request:224 payload:parameters onConnection:attempt.connection reply:^(id value,NSString *error){
  if(self.phoneAttempt!=attempt)return;
  if(error){[self finishAuth:nil error:error];return;}
  NSURL *url=[value isKindOfClass:NSDictionary.class]?LabCaptchaURL(value[@"link"]):nil;
  if(!url){[self finishAuth:nil error:@"captcha_unavailable"];return;}
  if(![attempt challengeActiveAt:LabElapsedNow()]){[self finishAuth:nil error:@"captcha_expired"];return;}
  [self showCaptcha:url attempt:attempt];
 }];
}
- (void)sendCodeRequest:(NSDictionary *)payload attempt:(LabPhoneAttempt *)attempt {
 if(self.phoneAttempt!=attempt)return;
 if([self.stage isEqual:@"code"]&&[self.authUntil timeIntervalSinceNow]<=0){[self expiredCode];return;}
 if(!payload||![self canContinuePhone]){[self finishAuth:nil error:@"captcha_cancelled"];return;}
 self.status.text=@"Запрашиваем код у MAX…";
 // A timeout may mean a code was sent. Never automatically repeat it.
 self.resendAt=[NSDate dateWithTimeIntervalSinceNow:60];
 [self.core request:17 payload:payload onConnection:attempt.connection reply:^(id value,NSString *error){
  if(self.phoneAttempt!=attempt)return;
  if([error isEqual:@"captcha.validation-failed"]){
   self.resendAt=nil;
   NSDictionary *challenge=[attempt challengeForError:error now:LabElapsedNow()];
   if(challenge){[self requestCaptcha:challenge attempt:attempt];return;}
  }
  if(error){[self finishAuth:nil error:error];return;}
  NSDictionary *info=LabPhoneCodeInfo(value);
  if(!info){[self finishAuth:nil error:@"unknown_auth_response"];return;}
  self.authToken=info[@"token"];self.authPhone=attempt.phone;
  self.authUntil=[NSDate dateWithTimeIntervalSinceNow:600];
  self.resendAt=[NSDate dateWithTimeIntervalSinceNow:[info[@"retryAfter"]doubleValue]];
  self.codeLength=[info[@"codeLength"]integerValue];
  [self cancelPhoneAttempt];self.busy=NO;[self loginForm:@"code"];
 }];
}
- (void)expiredCode {
 NSString *phone=self.authPhone;
 [self resetLogin];
 if(phone.length==12&&[self.stage isEqual:@"phone"]){
  [self textField:self.field shouldChangeCharactersInRange:NSMakeRange(0,0) replacementString:phone];
 }
 [self showError:@"phone_code_expired"];
}
- (void)stopResendTimer {
 [self.resendTimer invalidate];self.resendTimer=nil;
}
- (void)updateResendButton {
 if(!self.resendButton||![self.stage isEqual:@"code"]||self.form.hidden||self.backgroundAt||
    self.tabBarController.selectedIndex!=0||self.captcha||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive){
  [self stopResendTimer];return;
 }
 NSInteger seconds=(NSInteger)ceil(MAX(0,self.resendAt.timeIntervalSinceNow));
 UIButtonConfiguration *style=self.resendButton.configuration;
 style.title=seconds?[NSString stringWithFormat:@"Запросить снова через %ld с",(long)seconds]:@"Запросить снова";
 style.baseForegroundColor=seconds?UIColor.secondaryLabelColor:Mint();
 self.resendButton.configuration=style;
 self.resendButton.enabled=!self.busy&&seconds==0;
 if(seconds==0){[self stopResendTimer];return;}
 if(!self.resendTimer){
  __weak typeof(self) weak=self;
  self.resendTimer=[NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer){
   if(!weak){[timer invalidate];return;}
   [weak updateResendButton];
  }];
  [NSRunLoop.mainRunLoop addTimer:self.resendTimer forMode:NSRunLoopCommonModes];
 }
}
- (void)resendCode {
 if(!self.busy&&[self.stage isEqual:@"code"]&&self.authPhone.length)[self requestCode:self.authPhone resend:YES];
}
- (void)requestCode:(NSString *)phone resend:(BOOL)resend {
 if(self.busy||[self.core hasLogin])return;
 if(resend&&(!self.authToken.length||[self.authUntil timeIntervalSinceNow]<=0)){
  [self expiredCode];return;
 }
 if([self.resendAt timeIntervalSinceNow]>0){
  self.status.text=[NSString stringWithFormat:@"Повторный запрос через %ld с.",(long)ceil(MAX(1,self.resendAt.timeIntervalSinceNow))];
  UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,self.status.text);return;
 }
 self.busy=YES;self.submit.enabled=NO;self.resendButton.enabled=NO;[self.field resignFirstResponder];self.field.enabled=NO;
 self.status.textColor=UIColor.secondaryLabelColor;self.status.text=@"Подключаемся к MAX…";
 uint64_t revision=self.qrFlow.revision;
 [self.core connect:^(id v,NSString *error){
  if(revision!=self.qrFlow.revision)return;
  if(error){[self finishAuth:nil error:error];return;}
  self.phoneAttempt=[[LabPhoneAttempt alloc]initWithPhone:phone resend:resend connection:self.core.activeConnectionID];
  if(!self.phoneAttempt){[self finishAuth:nil error:@"invalid_phone"];return;}
  [self sendCodeRequest:[self.phoneAttempt firstRequest] attempt:self.phoneAttempt];
 }];
}
- (void)submitLogin {
 if([self.core hasLogin]){[self showError:@"already_authenticated"];return;}
 if(self.busy)return;
 NSString *stage=self.stage,*input=self.field.text?:@"";
 if([stage isEqual:@"phone"]){
  NSString *number=LabPhoneDestination(input);
  if(!number){[self showError:@"invalid_phone"];return;}
  [self requestCode:number resend:NO];return;
 }
 if([self.authUntil timeIntervalSinceNow]<=0){[self expiredCode];return;}
 if([stage isEqual:@"code"]&&(input.length!=(NSUInteger)self.codeLength||[input rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location!=NSNotFound)){
  self.status.text=@"Введите полный код.";UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,self.status.text);return;
 }
 if(!input.length||input.length>2048){
  self.status.text=input.length?@"Слишком длинный пароль.":@"Введите пароль.";
  UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,self.status.text);return;
 }
 uint64_t revision=self.qrFlow.revision;self.busy=YES;self.submit.enabled=NO;self.resendButton.enabled=NO;
 self.status.textColor=UIColor.secondaryLabelColor;self.status.text=@"Подключаемся к MAX…";[self.field resignFirstResponder];
 [self.core connect:^(id v,NSString *error){
  if(revision!=self.qrFlow.revision)return;
  if(error){[self finishAuth:nil error:error];return;}
  int op=[stage isEqual:@"password"]?115:18;
  NSDictionary *p=op==115?@{@"trackId":self.challenge?:@"",@"password":input}:@{@"token":self.authToken?:@"",@"verifyCode":input,@"authTokenType":@"CHECK_CODE"};
  [self.core request:op payload:p reply:^(id value,NSString *failure){
   if(revision!=self.qrFlow.revision)return;
   if(failure){[self finishAuth:nil error:failure];return;}
   [self.core acceptLogin:value guard:^BOOL{return revision==self.qrFlow.revision;} reply:^(id result,NSString *e){
    if(revision==self.qrFlow.revision)[self finishAuth:result error:e];
   }];
  }];
 }];
}
- (void)finishAuth:(NSDictionary *)result error:(NSString *)error{[self cancelPhoneAttempt];self.busy=NO;
 if(![self.stage isEqual:@"phone"])self.field.text=@"";
 if(error&&[error isEqual:@"auth.token-expired"]&&![self.core hasLogin]){[self expiredCode];return;}
 if(error){[self updateResendButton];[self endAuthBackground];if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)[self.core close];[self showError:error];return;}if([result[@"stage"]isEqual:@"password"]){self.authPhone=nil;self.authToken=nil;self.challenge=result[@"trackId"];self.authUntil=[NSDate dateWithTimeIntervalSinceNow:600];[self.qrTimer invalidate];self.qrTimer=nil;[self loginForm:@"password"];}else if([result[@"stage"]isEqual:@"done"]){[self stopResendTimer];self.resendButton=nil;self.authPhone=nil;self.authToken=nil;self.challenge=nil;self.authUntil=nil;[self.qrTimer invalidate];self.qrTimer=nil;[self endAuthBackground];self.settings.lastError=nil;self.settings.navigationController.tabBarItem.badgeValue=nil;[(LabShellController *)self.tabBarController refreshTabs];if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive){self.authNeedsOpenID=NO;[self openID];}else{self.authNeedsOpenID=YES;self.requiresUnlock=YES;self.needsInitialUnlock=YES;[self.core close];[self.core log:@"native.auth_saved_in_background" fields:@{}];}}}
- (void)checkEntry{if(!self.entryPending||!self.core.signedData.length||self.requiresUnlock||self.needsInitialUnlock||![self.core hasLogin]||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;self.entryPending=NO;[self.autoReply checkOnEntry];}
- (NSTimeInterval)lockDelay{NSNumber *delay=self.core.preferences[@"lockDelay"];return [@[@0,@30,@120]containsObject:delay]?delay.doubleValue:30;}
- (void)options:(NSString *)kind{__weak typeof(self) weak=self;LabOptionsController *screen=[[LabOptionsController alloc]initWithCore:self.core autoReply:self.autoReply kind:kind changed:^{NativeController *s=weak;[s.settings refresh];if([kind isEqual:@"display"]){if([s.core.preferences[@"display"]isEqual:@"native"])[s showNative];else [s openOriginal:@"/home"];}}];[self.settings.navigationController pushViewController:screen animated:YES];}
- (void)hideNative{if(self.nativeCard.parentViewController){[self.nativeCard suspend];[self.nativeCard willMoveToParentViewController:nil];[self.nativeCard.view removeFromSuperview];[self.nativeCard removeFromParentViewController];}}
- (void)showNative{
 if(![self.core hasLogin]||self.requiresUnlock||self.returnGeneration)return;
 if([self.web.URL.host isEqual:@"digital-id.max.ru"]){NSUInteger generation=++self.originalGeneration;self.pendingDocument=nil;[self.web evaluateJavaScript:@"window.__labCancelDocuments?.()" completionHandler:nil];[self.web callAsyncJavaScript:@"if(window.__labFlushStorage)await window.__labFlushStorage();return true;" arguments:@{} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id result,NSError *error){if(generation!=self.originalGeneration||self.requiresUnlock)return;if(error){[self.core log:@"native.web_storage_failed" fields:@{@"stage":@"native_switch"}];[self showError:@"storage_failed"];return;}[self.core cancelBiometry];self.activePage=NSUUID.UUID.UUIDString;[self.web stopLoading];[self.web loadHTMLString:@"" baseURL:nil];[self showNativeReady];}];}else[self showNativeReady];
}
- (void)showNativeReady{if(![self.core hasLogin]||self.requiresUnlock)return;self.originalGeneration++;self.pendingDocument=nil;[self.web evaluateJavaScript:@"window.__labCancelDocuments?.()" completionHandler:nil];self.temporaryOriginal=NO;self.web.hidden=YES;self.authScroll.hidden=YES;[self.loading stopAnimating];self.form.hidden=YES;self.canGoBack=NO;self.edgeBack.enabled=NO;self.view.backgroundColor=BG();if(!self.nativeCard){__weak typeof(self) weak=self;self.nativeCard=[[LabNativeIDController alloc]initWithCore:self.core openOriginal:^(NSString *path){[weak openOriginal:path];}];self.nativeCard.launched=^{[weak checkEntry];};self.nativeCard.createPhoto=^{[weak external:[NSURL URLWithString:@"gosuslugi://trustedphoto/create"]];};}if(!self.nativeCard.parentViewController){[self addChildViewController:self.nativeCard];self.nativeCard.view.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:self.nativeCard.view];[NSLayoutConstraint activateConstraints:@[[self.nativeCard.view.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],[self.nativeCard.view.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],[self.nativeCard.view.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],[self.nativeCard.view.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]]];[self.nativeCard didMoveToParentViewController:self];
  // A child installed after its parent appeared may not receive an initial
  // appearance callback. The card coalesces this with viewDidAppear.
  if(self.view.window&&self.tabBarController.selectedIndex==0)[self.nativeCard refresh];
 }}
- (void)checkPhoto {
 if(![self returnUnlocked]||self.returnGeneration)return;
 self.inspectedPhotoUntil=nil;
 if(![self resumeReturn:YES])[self.settings refresh];
}
- (void)openID{
 if(self.returnGeneration)return;
 if([self.core.preferences[@"display"]isEqual:@"native"])[self showNative];else[self openOriginal:@"/home"];}
- (void)configureOfficialScripts{
 [self finishDeleteConsent:NO];
 NSMutableDictionary *seed=[NSMutableDictionary dictionary];NSDictionary *web=self.core.record[@"storage"][@"web"];
 for(NSString *key in web)if(LabWebStorageKeyAllowed(key)&&[web[key]isKindOfClass:NSString.class])seed[key]=web[key];
 NSString *storage=[NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"native-storage" withExtension:@"js"] encoding:NSUTF8StringEncoding error:nil]?:@"";
 NSString *bridge=[NSString stringWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"native-bridge" withExtension:@"js"] encoding:NSUTF8StringEncoding error:nil]?:@"";
 self.activePage=NSUUID.UUID.UUIDString;NSString *source=[NSString stringWithFormat:@"window.__labPageNonce=%@;window.__labStorageSeed=%@;\n%@\n%@",LabJSON(self.activePage),LabJSON(seed),storage,bridge];
 WKUserContentController *controller=self.web.configuration.userContentController;[controller removeAllUserScripts];[controller addUserScript:[[WKUserScript alloc]initWithSource:source injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
}
- (void)loadOfficial:(NSURL *)url generation:(NSUInteger)generation{
 void(^load)(void)=^{if(generation!=self.originalGeneration)return;[self configureOfficialScripts];
  if(self.photoPageGeneration==generation&&self.web.URL)[self installWeb:self.web.configuration];
  [self.web loadRequest:[NSURLRequest requestWithURL:url]];};
 if([self.web.URL.host isEqual:@"digital-id.max.ru"]){[self.web callAsyncJavaScript:@"if(window.__labFlushStorage)await window.__labFlushStorage();return true;" arguments:@{} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id result,NSError *error){if(generation!=self.originalGeneration)return;if(error){[self.core log:@"native.web_storage_failed" fields:@{@"stage":@"flush"}];[self showError:@"storage_failed"];return;}load();}];}else load();
}
- (void)refreshOriginal{[self.web.scrollView.refreshControl endRefreshing];if(!self.requiresUnlock)[self openOriginal:self.currentOriginalPath?:@"/home"];}
- (void)openOriginal:(NSString *)path{
 if(self.requiresUnlock||self.returnGeneration)return;if(self.nativeCard.parentViewController||!self.web.hidden)[self.core cancelBiometry];[self finishDeleteConsent:NO];self.currentOriginalPath=path;
 BOOL refreshPhoto=self.photoPageGeneration&&self.photoPageGeneration==self.originalGeneration&&[path isEqual:@"/home"];
 NSUInteger generation=++self.originalGeneration;
 if(refreshPhoto){self.photoPageGeneration=generation;self.photoPageStatus=nil;[self clearPhotoWarning];}
 self.pendingDocument=[@{@"/documents":@"documents",@"/document/passport/self":@"passport",@"/document/snils/self":@"snils",@"/document/oms/self":@"oms"}objectForKey:path];[self.web evaluateJavaScript:@"window.__labCancelDocuments?.()" completionHandler:nil];[self hideNative];
 if([self.core hasLogin]&&self.web.hidden)[self loginForm:@"restore"];self.status.text=@"Открываем Цифровой ID…";
 [self.core launch:LabDocumentStart(path) reply:^(id url,NSString *error){if(generation!=self.originalGeneration)return;if(error){[self showError:error];return;}
  self.temporaryOriginal=[self.core.preferences[@"display"]isEqual:@"native"];self.web.hidden=NO;[self.loading stopAnimating];self.form.hidden=YES;self.authScroll.hidden=YES;self.canGoBack=NO;self.edgeBack.enabled=self.temporaryOriginal;[self loadOfficial:url generation:generation];[self checkEntry];
 }];
}

- (void)startQR{
 if([self.core hasLogin]){[self showError:@"already_authenticated"];return;}if(self.busy)return;
 [self endAuthBackground];[self.qrTimer invalidate];self.qrTimer=nil;self.qrTrack=nil;self.qrLink=nil;self.authToken=nil;self.challenge=nil;self.authUntil=nil;uint64_t revision=LabQRStart(&_qrFlow);self.stage=@"qr_creating";self.busy=YES;self.authBackgroundStopCause=nil;
 [self clearForm];[self loginHeading:@"Вход по QR-коду"];
 self.status=[self label:@"Запрашиваем код у MAX…" size:17];self.status.textAlignment=NSTextAlignmentNatural;
 [self.form addArrangedSubview:self.status];[self.form addArrangedSubview:[self button:@"Отмена" action:@selector(resetLogin)]];
 [self.core connect:^(id v,NSString *error){if(revision!=self.qrFlow.revision)return;if(error){self.busy=NO;LabQRStop(&self->_qrFlow,revision,LabQRConnectionLost);[self showQRRecovery];return;}NSUInteger connection=self.core.activeConnectionID;
 [self.core request:288 payload:nil onConnection:connection reply:^(id value,NSString *e){if(revision!=self.qrFlow.revision)return;self.busy=NO;NSDictionary *qrParameters=e?nil:LabQRParameters(value);if(!qrParameters||!LabQRCreated(&self->_qrFlow,revision,connection,LabElapsedNow(),[qrParameters[@"ttl"]doubleValue])||connection!=self.core.activeConnectionID){LabQRStop(&self->_qrFlow,revision,connection==self.core.activeConnectionID?LabQRRejected:LabQRConnectionLost);[self showQRRecovery];return;}
 self.qrTrack=qrParameters[@"trackId"];self.qrLink=qrParameters[@"link"];self.settings.lastError=nil;self.settings.navigationController.tabBarItem.badgeValue=nil;[(LabShellController *)self.tabBarController refreshTabs];[self.core log:@"native.qr_ready" fields:@{@"ttlMs":@([qrParameters[@"ttl"]doubleValue]*1000)}];
 UIView *card=LabLoginQRCard(self.qrLink);if(!card){LabQRStop(&self->_qrFlow,revision,LabQRRejected);[self showQRRecovery];return;}
 [self clearForm];self.stage=@"qr";UILabel *heading=[self loginHeading:@"Вход по QR-коду"];
 self.status=[self label:@"Откройте MAX или отсканируйте код в MAX на другом устройстве." size:16];
 self.status.textAlignment=NSTextAlignmentNatural;[self.status.heightAnchor constraintGreaterThanOrEqualToConstant:ceil(self.status.font.lineHeight*3)].active=YES;[self.form addArrangedSubview:self.status];[self.form addArrangedSubview:card];
 UIButton *open=[self button:@"Открыть MAX" action:@selector(openQR)];[self.form addArrangedSubview:open];[self.form addArrangedSubview:[self button:@"Другой способ входа" action:@selector(resetLogin)]];
 if(self.view.window&&!self.privacy.superview)UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,heading);
 __weak typeof(self) weak=self;self.qrTimer=[NSTimer scheduledTimerWithTimeInterval:[qrParameters[@"interval"]doubleValue] repeats:YES block:^(NSTimer *timer){[weak pollQR];}];
 }];}];
}
- (void)openQR{if(!self.qrLink||(self.qrFlow.phase!=LabQRWaiting&&self.qrFlow.phase!=LabQRChecking))return;
 if(LabElapsedNow()>=self.qrFlow.deadline||self.core.activeConnectionID!=self.qrFlow.connection){
  LabQRStop(&_qrFlow,self.qrFlow.revision,LabElapsedNow()>=self.qrFlow.deadline?LabQRExpired:LabQRConnectionLost);[self showQRRecovery];return;
 }
 [UIApplication.sharedApplication openURL:self.qrLink options:@{} completionHandler:nil];}
- (void)showQRRecovery{
 [self.qrTimer invalidate];self.qrTimer=nil;self.busy=NO;self.qrTrack=nil;self.qrLink=nil;[self endAuthBackground];
 if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive){[self.core close];return;}
 self.stage=@"qr_recovery";self.web.hidden=YES;self.form.hidden=NO;self.authScroll.hidden=NO;[self clearForm];[self loginHeading:self.qrFlow.reason==LabQRBackgroundExpired?@"Ожидание входа остановлено":@"Нужен новый QR-код"];
 NSString *reason=self.qrFlow.reason==LabQRExpired?@"Срок QR истёк. Создайте новый и подтвердите вход в MAX.":self.qrFlow.reason==LabQRRejected?@"Не удалось завершить подтверждение этого QR. Создайте новый код.":self.qrFlow.reason==LabQRBackgroundExpired?@"iOS завершила фоновое ожидание. Чтобы продолжить вход, создайте новый QR.":@"Соединение подтверждения прервалось. Старый QR больше не проверяется — создайте новый.";
 self.status=[self label:reason size:16];self.status.textAlignment=NSTextAlignmentNatural;[self.form addArrangedSubview:self.status];[self.form addArrangedSubview:[self button:@"Создать новый QR" action:@selector(startQR)]];[self.form addArrangedSubview:[self button:@"Другой способ входа" action:@selector(resetLogin)]];
 NSString *label=self.qrFlow.reason==LabQRExpired?@"expired":self.qrFlow.reason==LabQRRejected?@"rejected":self.qrFlow.reason==LabQRBackgroundExpired?@"background_expired":@"connection_lost";[self.core log:@"native.qr_recovery" fields:@{@"reason":label,@"cause":self.authBackgroundStopCause?:@"none"}];
}
- (void)pollQR{
 if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;LabQRAction action=LabQRBeginCheck(&_qrFlow,LabElapsedNow(),self.core.activeConnectionID);if(action==LabQRRecover){[self showQRRecovery];return;}if(action!=LabQRPoll||!self.qrTrack)return;
 uint64_t revision=self.qrFlow.revision;NSUInteger connection=self.qrFlow.connection;NSString *track=self.qrTrack;self.status.text=@"Проверяем подтверждение MAX…";
 [self.core request:289 payload:@{@"trackId":track} onConnection:connection reply:^(id value,NSString *error){if(!LabQRMatches(&self->_qrFlow,revision,connection,LabQRChecking))return;NSString *confirmation=LabQRConfirmationState(value);BOOL valid=!error;if(valid)[self.core log:@"native.qr_confirmation" fields:@{@"state":confirmation}];LabQRAction next=LabQRChecked(&self->_qrFlow,revision,connection,self.core.activeConnectionID,LabElapsedNow(),valid,valid&&[confirmation isEqual:@"confirmed"]);if(next==LabQRRecover){[self showQRRecovery];return;}if(next!=LabQRFinish){if(LabQRMatches(&self->_qrFlow,revision,connection,LabQRWaiting)){self.status.text=[confirmation isEqual:@"unsupported"]?@"Ожидаем подтверждение MAX. Этот QR остаётся на экране до истечения срока.":@"Подтвердите вход в MAX и вернитесь в Lab ID.";}return;}
 [self.qrTimer invalidate];self.qrTimer=nil;
 [self.core request:291 payload:@{@"trackId":track} onConnection:connection reply:^(id v,NSString *e){if(!LabQRMatches(&self->_qrFlow,revision,connection,LabQRCompleting))return;if(e){LabQRStop(&self->_qrFlow,revision,self.core.activeConnectionID==connection?LabQRRejected:LabQRConnectionLost);[self showQRRecovery];return;}
 [self.core acceptLogin:v guard:^BOOL{return LabQRMatches(&self->_qrFlow,revision,connection,LabQRCompleting)&&self.core.activeConnectionID==connection;} reply:^(id result,NSString *failure){if(!LabQRMatches(&self->_qrFlow,revision,connection,LabQRCompleting))return;if(failure){LabQRStop(&self->_qrFlow,revision,self.core.activeConnectionID==connection?LabQRRejected:LabQRConnectionLost);[self showQRRecovery];return;}LabQRCancel(&self->_qrFlow);self.qrTrack=nil;self.qrLink=nil;[self finishAuth:result error:nil];}];
 }];}];
}

- (void)goBack{if(self.temporaryOriginal&&!self.canGoBack){[self showNative];return;}[self.web evaluateJavaScript:@"window.WebApp?.receiveEvent('WebAppBackButtonPressed',{})" completionHandler:nil];}
- (void)respond:(NSNumber *)identifier page:(NSString *)page value:(id)value error:(NSString *)error{NSString *js=[NSString stringWithFormat:@"window.__labReply(%@,%@,%@,%@)",identifier,LabJSON(value?:@{}),LabJSON(error?:NSNull.null),LabJSON(page)];[self.web evaluateJavaScript:js completionHandler:nil];}
- (void)finishDeleteConsent:(BOOL)allowed{
 void(^completion)(BOOL)=self.deleteConsentReply;if(!completion)return;
 BOOL approved=allowed&&LabDeleteConsentAllowed(self.deleteConsentPage,self.activePage,[self.core hasLogin],!self.requiresUnlock,!self.web.hidden&&self.tabBarController.selectedIndex==0,UIApplication.sharedApplication.applicationState==UIApplicationStateActive,self.deleteConsentBegan,LabElapsedNow());
 UIAlertController *alert=self.deleteConsent;NSTimeInterval elapsed=LabElapsedNow()-self.deleteConsentBegan;self.deleteConsentReply=nil;self.deleteConsent=nil;self.deleteConsentID=nil;self.deleteConsentPage=nil;self.deleteConsentRevision++;
 if(alert.presentingViewController)[alert dismissViewControllerAnimated:NO completion:nil];
 [self.core log:@"native.profile_delete_consent" fields:@{@"status":approved?@"approved":@"cancelled",@"elapsedMs":@((NSUInteger)(MAX(0,elapsed)*1000))}];completion(approved);
}
- (void)confirmProfileDeletion:(NSNumber *)identifier page:(NSString *)page reply:(void(^)(BOOL))reply{
 if(self.deleteConsentReply||[self presenter].presentedViewController||!LabDeleteConsentAllowed(page,self.activePage,[self.core hasLogin],!self.requiresUnlock,!self.web.hidden&&self.tabBarController.selectedIndex==0,UIApplication.sharedApplication.applicationState==UIApplicationStateActive,LabElapsedNow(),LabElapsedNow())){reply(NO);return;}
 self.deleteConsentID=identifier;self.deleteConsentPage=page;self.deleteConsentReply=reply;self.deleteConsentBegan=LabElapsedNow();NSUInteger revision=++self.deleteConsentRevision;
 UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Удаление профиля ID" message:@"Оригинальная страница MAX запрашивает удаление прежнего Цифрового ID. Затем потребуется заново подключить документы и настроить ПИН-код; локальное фото будет очищено.\n\nПродолжайте, только если хотите удалить профиль ID и пройти настройку заново." preferredStyle:UIAlertControllerStyleAlert];self.deleteConsent=alert;__weak typeof(self) weak=self;
 [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a){NativeController *owner=weak;if(owner.deleteConsentRevision==revision)[owner finishDeleteConsent:NO];}]];
 [alert addAction:[UIAlertAction actionWithTitle:@"Удалить профиль ID" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a){NativeController *owner=weak;if(owner.deleteConsentRevision==revision)[owner finishDeleteConsent:YES];}]];
 [self.core log:@"native.profile_delete_consent" fields:@{@"status":@"shown"}];[[self presenter]presentViewController:alert animated:YES completion:nil];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,60*NSEC_PER_SEC),dispatch_get_main_queue(),^{NativeController *owner=weak;if(owner&&owner.deleteConsentRevision==revision)[owner finishDeleteConsent:NO];});
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message{WKSecurityOrigin *origin=message.frameInfo.securityOrigin;if(!message.frameInfo.isMainFrame||![origin.protocol isEqual:@"https"]||![origin.host isEqual:@"digital-id.max.ru"]||(origin.port!=0&&origin.port!=443))return;id body=message.body;if(![body isKindOfClass:NSDictionary.class]||![body[@"id"]isKindOfClass:NSNumber.class]||![body[@"args"]isKindOfClass:NSDictionary.class])return;NSNumber *identifier=body[@"id"];NSString *page=body[@"page"];if(![page isKindOfClass:NSString.class]||page.length!=36||![page isEqual:self.activePage]||message.webView!=self.web)return;NSDictionary *args=body[@"args"];if([body[@"action"]isEqual:@"cancelRequest"]){if([args[@"id"]isKindOfClass:NSNumber.class]&&[args[@"id"]isEqual:self.deleteConsentID]&&[page isEqual:self.deleteConsentPage])[self finishDeleteConsent:NO];return;}if(self.requiresUnlock||self.needsInitialUnlock||self.backgroundAt||self.web.hidden||![self.core hasLogin]){
  [self respond:identifier page:page value:nil error:@"login_required"];return;
 }
 if([body[@"action"]isEqual:@"localStorage"]){if(![args[@"key"]isKindOfClass:NSString.class]||!(args[@"value"]==NSNull.null||[args[@"value"]isKindOfClass:NSString.class]))return;[self.core storage:@"WebAppLocalStorageSaveKey" args:args reply:^(id v,NSString *e){[self respond:identifier page:page value:v error:e];if(!e&&[args[@"key"]isEqual:@"photo::digitalId"]&&args[@"value"]!=NSNull.null)[self observePhoto:nil saved:YES];if(e){[self.core log:@"native.web_storage_failed" fields:@{@"stage":@"save"}];[self showError:@"storage_failed"];}}];return;}
 if(self.returnGeneration){[self respond:identifier page:page value:nil error:@"operation_busy"];return;}
 if([body[@"action"]isEqual:@"navigation"]){if(self.pendingDocument&&[args[@"destination"]isEqual:self.pendingDocument]&&[@[@"opened",@"unavailable"]containsObject:args[@"status"]]){self.pendingDocument=nil;[self.core log:@"native.document_navigation" fields:@{@"status":args[@"status"],@"destination":args[@"destination"]}];if([args[@"status"]isEqual:@"unavailable"])[self toast:@"Открыта главная страница ID. Выберите документы на ней."];}return;}
 NSUInteger requestGeneration=self.originalGeneration;
 LabReply done=^(id v,NSString *e){
  if(![self.activePage isEqual:page])return;
  if(self.requiresUnlock||self.backgroundAt||self.web.hidden||![self.core hasLogin]){
   [self respond:identifier page:page value:nil error:@"login_required"];return;
  }
  if(requestGeneration==self.originalGeneration&&self.photoPageGeneration&&self.photoPageGeneration==self.originalGeneration&&
     [body[@"action"]isEqual:@"http"]&&[args[@"method"]isEqual:@"POST"]&&
     [[NSURL URLWithString:args[@"url"]].path isEqual:@"/digital-id-verify-photo"]){
   [self observePhoto:LabPhotoStatus(e?nil:v) saved:NO];
  }
  [self respond:identifier page:page value:v error:e];
 };if([body[@"action"]isEqual:@"http"]){if(![args[@"url"]isKindOfClass:NSString.class]||![args[@"method"]isKindOfClass:NSString.class])return;NSString *data=args[@"body"]==NSNull.null?nil:args[@"body"];if(data&&![data isKindOfClass:NSString.class]){done(nil,@"invalid_body");return;}if(!LabAllowedAPI(args[@"url"])){done(nil,@"upstream_address_denied");return;}if(LabProfileDeleteNeedsConfirmation(args[@"url"],args[@"method"])){
 [self confirmProfileDeletion:identifier page:page reply:^(BOOL approved){if(!approved){done(nil,@"profile_delete_cancelled");return;}[self.core api:[NSURL URLWithString:args[@"url"]] method:args[@"method"] body:data reply:done];}];
 }else if([args[@"method"]isEqual:@"DELETE"])done(nil,@"upstream_address_denied");else [self.core api:[NSURL URLWithString:args[@"url"]] method:args[@"method"] body:data reply:done];return;}if(![body[@"action"]isEqual:@"bridge"])return;NSString *type=args[@"type"];NSDictionary *a=args[@"args"];if(![type isKindOfClass:NSString.class]||![a isKindOfClass:NSDictionary.class])return;
 if([@[@"WebAppBiometryGetInfo",@"WebAppBiometryRequestAccess",@"WebAppBiometryRequestAuth",@"WebAppBiometryUpdateToken"]containsObject:type]){
  if(self.tabBarController.selectedIndex!=0||!self.web.window||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive){
   [self.core log:@"native.biometry_blocked" fields:@{@"status":@"not_visible"}];
   done(nil,@"biometry_denied");return;
  }
  [self.core biometry:type args:a reply:done];return;
 }if([@[@"WebAppSecureStorageGetKey",@"WebAppSecureStorageSaveKey",@"WebAppSecureStorageClear",@"WebAppDeviceStorageGetKey",@"WebAppDeviceStorageSaveKey",@"WebAppDeviceStorageClear"]containsObject:type]){[self.core storage:type args:a reply:done];return;}if([type isEqual:@"WebAppOpenLink"]||[type isEqual:@"WebAppOpenMaxLink"]){if([a[@"url"]isKindOfClass:NSString.class])[self external:[NSURL URLWithString:a[@"url"]]];done(@{},nil);return;}if([type isEqual:@"WebAppSetupBackButton"]){self.canGoBack=[a[@"isVisible"]isKindOfClass:NSNumber.class]&&[a[@"isVisible"]boolValue];self.edgeBack.enabled=self.canGoBack||self.temporaryOriginal;self.web.accessibilityCustomActions=(self.canGoBack||self.temporaryOriginal)?@[[[UIAccessibilityCustomAction alloc]initWithName:@"Назад" target:self selector:@selector(accessibilityBack)]]:@[];done(@{},nil);return;}if([type isEqual:@"WebAppClose"]){done(@{},nil);return;}if([type isEqual:@"WebAppGetLaunchContext"]){done(@{@"entryPoint":@"default"},nil);return;}if([type isEqual:@"WebAppRequestPhone"]){[self.core connect:^(id v,NSString *e){if(e)done(nil,e);else[self.core request:106 payload:@{@"botId":@8250447} reply:done];}];return;}if([type isEqual:@"WebAppNfcGetInfo"]){done(@{@"available":@NO,@"enabled":@NO,@"accessRevoked":@NO},nil);return;}if([type isEqual:@"WebAppSetupSwipesBehavior"]){done(@{@"allowVerticalSwipes":@([a[@"allowVerticalSwipes"]isKindOfClass:NSNumber.class]&&[a[@"allowVerticalSwipes"]boolValue])},nil);return;}if([type hasPrefix:@"WebAppHapticFeedback"]){[[UISelectionFeedbackGenerator new]selectionChanged];done(@{},nil);return;}done(@{@"error":@{@"code":@"client.unsupported_method.unsupported_method"}},nil);}
- (void)external:(NSURL *)url{if(self.requiresUnlock||self.backgroundAt||self.tabBarController.selectedIndex!=0||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;if([url.absoluteString isEqual:@"gosuslugi://trustedphoto/create"]){
 if(self.returnGeneration)return;
 if(![self.core beginPhoto]){[self showError:@"storage_failed"];return;}
 [self clearPhotoWarning];NSDate *until=self.core.photoUntil;self.photoPageGeneration=0;
 [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL success){
  if(!success&&[self.core.photoUntil isEqual:until]){
   [self finishPhotoWait:until];[self showError:@"gosuslugi_unavailable"];
  }
 }];return;}if([url.absoluteString isEqual:@"https://www.gosuslugi.ru/help/mobile"]&&[self.core.photoUntil timeIntervalSinceNow]>0)return;NSURLComponents *u=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];NSString *host=u.host.lowercaseString;BOOL allowed=[host isEqual:@"gosuslugi.ru"]||[host hasSuffix:@".gosuslugi.ru"]||[host isEqual:@"max.ru"]||[host isEqual:@"ext-service.oneme.ru"];if(![u.scheme isEqual:@"https"]||!allowed||u.user||u.password||u.port){[self showError:@"external_link_denied"];return;}[UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];}
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler{NSURLComponents *u=[NSURLComponents componentsWithURL:action.request.URL resolvingAgainstBaseURL:NO];if([u.scheme isEqual:@"https"]&&[u.host isEqual:@"digital-id.max.ru"]&&!u.user&&!u.password&&!u.port){decisionHandler(WKNavigationActionPolicyAllow);return;}decisionHandler(WKNavigationActionPolicyCancel);if(action.navigationType==WKNavigationTypeLinkActivated)[self external:action.request.URL];}
- (void)webView:(WKWebView *)webView decidePolicyForNavigationResponse:(WKNavigationResponse *)navigationResponse decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler{
 if(navigationResponse.isForMainFrame&&[navigationResponse.response isKindOfClass:NSHTTPURLResponse.class]){NSInteger status=[(NSHTTPURLResponse *)navigationResponse.response statusCode];if(status>=400){[self.core log:@"native.id_page_failed" fields:@{@"httpStatus":@(status)}];decisionHandler(WKNavigationResponsePolicyCancel);if(!self.web.hidden&&!self.nativeCard.parentViewController){[self loginForm:@"restore"];[self showError:@"id_page_unavailable"];}return;}}
 decisionHandler(WKNavigationResponsePolicyAllow);
}
- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation{if(self.pendingDocument)[self.web evaluateJavaScript:[NSString stringWithFormat:@"window.__labOpenDocument?.(%@)",LabJSON(self.pendingDocument)] completionHandler:nil];}
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error{if(error.code!=NSURLErrorCancelled&&!self.web.hidden&&!self.nativeCard.parentViewController){[self loginForm:@"restore"];[self showError:@"network_failed"];}}
- (BOOL)returnUnlocked {
 return !self.needsInitialUnlock&&!self.requiresUnlock&&!self.backgroundAt&&[self.core hasLogin]&&
        UIApplication.sharedApplication.applicationState==UIApplicationStateActive;
}
- (BOOL)documentsPending {
 return self.core.pendingState!=nil||self.core.record[@"esiaState"]!=nil;
}
- (BOOL)hasLocalPhoto {
 id photo=LabStoredValue(self.core.record[@"storage"][@"web"][@"photo::digitalId"]);
 if(![photo isKindOfClass:NSString.class]||![photo length]||[photo length]>=3*1024*1024)return NO;
 NSRange prefix=[photo rangeOfString:@"base64,"];
 if(prefix.location!=NSNotFound)photo=[photo substringFromIndex:NSMaxRange(prefix)];
 NSData *bytes=[[NSData alloc]initWithBase64EncodedString:photo options:0];
 return bytes.length&&[UIImage imageWithData:bytes]!=nil;
}
- (void)finishPhotoWait:(NSDate *)until {
 // cancelExternal removes both intents. Never touch a document flow, another
 // photo request or a callback already consumed by LabCore.
 if(!until||![self.core.photoUntil isEqual:until]||[self documentsPending])return;
 BOOL saved=[self.core cancelExternal];
 [self.core log:@"native.photo_wait_closed" fields:@{@"saved":@(saved)}];
 [self.settings refresh];
}
- (void)clearPhotoWarning {
 if([self.settings.lastError isEqual:self.photoWarning]){
  self.settings.lastError=nil;self.settings.navigationController.tabBarItem.badgeValue=nil;
  [(LabShellController *)self.tabBarController refreshTabs];[self.notice removeFromSuperview];
 }
 self.photoWarning=nil;
}
- (void)showPhotoWarning:(NSString *)message {
 self.photoWarning=message;self.settings.lastError=message;
 self.settings.navigationController.tabBarItem.badgeValue=@"!";
 [(LabShellController *)self.tabBarController refreshTabs];
 if(!self.form.hidden){
  self.status.text=message;[self.loading stopAnimating];self.submit.hidden=NO;
  [self.submit setTitle:@"Открыть ID" forState:UIControlStateNormal];
 }
 // A suspended operation can complete synchronously inside finishUnlock.
 // Announce after the privacy cover has actually been removed.
 dispatch_async(dispatch_get_main_queue(),^{
  if(![self returnUnlocked]||![self.photoWarning isEqual:message])return;
  if(self.form.hidden)[self toast:message];
  else UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,message);
 });
}
- (void)observePhoto:(NSString *)status saved:(BOOL)saved {
 if(!self.photoPageGeneration||self.photoPageGeneration!=self.originalGeneration)return;
 if(status)self.photoPageStatus=status;
 BOOL local=[self hasLocalPhoto];
 [self.core log:@"native.photo_result" fields:@{@"stage":saved?@"storage":@"official",
   @"status":self.photoPageStatus?:@"unknown",@"local":@(local)}];
 if(status&&!LabPhotoCanContinue(status,local)){
  [self showPhotoWarning:[self.core.photoUntil timeIntervalSinceNow]>0?
    @"Фото пока не подтверждено. В настройках выберите «Проверить фото».":
    @"Фото пока не подтверждено. Потяните страницу ID вниз, чтобы обновить её."];
 }else if(LabPhotoCanContinue(self.photoPageStatus,local))[self clearPhotoWarning];
 // A photo_created response starts the official PIN/upgrade flow. Only the
 // original page may persist the photo. Never copy a probe response into ID.
 if((saved||[self.photoPageStatus isEqual:@"valid"])&&
    LabPhotoCanFinish(self.photoPageStatus,local,self.inspectedPhotoUntil,self.core.photoUntil,
                      [self documentsPending],NSDate.date)){
  [self finishPhotoWait:self.inspectedPhotoUntil];
 }
}
- (void)clearReturn {
 [self clearPhotoWarning];self.returnGeneration=0;self.returnStep=nil;self.returnCallback=NO;self.returnProbing=NO;
 self.pendingReturnURL=nil;self.pendingReturnUntil=nil;
 self.inspectedPhotoUntil=nil;self.photoPageGeneration=0;self.interruptedPhotoPage=0;self.photoPageStatus=nil;
}
- (void)advanceReturn:(NSUInteger)generation step:(void (^)(NativeController *))step {
 if(!generation||self.returnGeneration!=generation)return;
 if(self.originalGeneration!=generation||![self.core hasLogin]){
  self.returnGeneration=0;self.returnStep=nil;
  [self.core log:@"native.return_ignored" fields:@{@"reason":@"stale"}];
  return;
 }
 // A late system URL wins over a plain op160 launch. Wait for that launch
 // before starting another so it cannot overwrite the callback's signed data.
 if(!self.returnCallback&&self.pendingReturnURL){
  self.returnGeneration=0;self.returnStep=nil;[self resumeReturn:NO];return;
 }
 if(![self returnUnlocked]){self.returnStep=step;return;}
 self.returnStep=nil;
 if(!self.returnCallback&&!LabReturnMatches(NO,self.inspectedPhotoUntil,[self documentsPending],
                                           self.core.photoUntil,NSDate.date)){
  self.returnGeneration=0;
  [self.core log:@"native.return_ignored" fields:@{@"reason":@"expired_or_cancelled"}];
  if(self.web.hidden)[self openID];
  return;
 }
 step(self);
}
- (void)returnFailed:(NSString *)error message:(NSString *)message {
 self.returnGeneration=0;
 if(error){[self showError:error];return;}
 if(self.web.hidden&&[self.core.preferences[@"display"]isEqual:@"native"])[self showNative];
 [self showPhotoWarning:message];
 [self checkEntry];
}
- (void)presentReturn:(NSURL *)target error:(NSString *)error photo:(BOOL)photo generation:(NSUInteger)generation {
 if(!target){[self returnFailed:error?:@"network_failed" message:nil];return;}
 // Changing only #WebAppData can be a same-document navigation in WebKit.
 // Flush the old page, then boot a fresh document using the same ephemeral
 // data store and the latest encrypted seed. A new nonce retires old replies.
 void (^present)(NativeController *)=^(NativeController *owner){
  if(![target isEqual:owner.core.lastLaunch]){[owner returnFailed:@"operation_busy" message:nil];return;}
  owner.returnGeneration=0;owner.currentOriginalPath=@"/home";
  owner.temporaryOriginal=[owner.core.preferences[@"display"]isEqual:@"native"];
  owner.photoPageGeneration=photo&&!error?generation:0;owner.photoPageStatus=nil;
  owner.settings.lastError=nil;owner.settings.navigationController.tabBarItem.badgeValue=nil;
  [(LabShellController *)owner.tabBarController refreshTabs];
  [owner configureOfficialScripts];
  if(owner.web.URL)[owner installWeb:owner.web.configuration];
  owner.canGoBack=NO;owner.edgeBack.enabled=owner.temporaryOriginal;
  owner.web.hidden=NO;[owner.loading stopAnimating];owner.form.hidden=YES;owner.authScroll.hidden=YES;
  [owner.web loadRequest:[NSURLRequest requestWithURL:target]];
  [owner.core log:@"native.return_page" fields:@{@"photo":@(photo),@"businessError":@(error!=nil)}];
  if(error)[owner showError:error];else [owner checkEntry];
 };
 if(![self.web.URL.host isEqual:@"digital-id.max.ru"]){present(self);return;}
 [self.web callAsyncJavaScript:@"if(window.__labFlushStorage)await window.__labFlushStorage();return true;"
     arguments:@{} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:^(id result,NSError *failure){
  [self advanceReturn:generation step:^(NativeController *owner){
   if(failure){[owner returnFailed:@"storage_failed" message:nil];return;}
   present(owner);
  }];
 }];
}
- (void)inspectPhoto:(NSURL *)target generation:(NSUInteger)generation {
 NSString *device=self.core.record[@"deviceId"];
 if(![device isKindOfClass:NSString.class]||!device.length){[self returnFailed:@"storage_failed" message:nil];return;}
 // No callback was delivered. This read-only check omits photo_hash. It is
 // not a substitute for op105 and must never create a profile or set a PIN.
 self.returnProbing=YES;
 [self.core api:[NSURL URLWithString:@"https://ext-api.max.ru/digital-id-verify-photo"]
         method:@"POST" body:LabJSON(@{@"device_id":device}) reply:^(id value,NSString *failure){
  if(generation!=self.returnGeneration)return;
  self.returnProbing=NO;
  NSString *status=LabPhotoStatus(failure?nil:value);
  [self advanceReturn:generation step:^(NativeController *owner){
   BOOL local=[owner hasLocalPhoto];
   [owner.core log:@"native.photo_result" fields:@{@"stage":@"foreground",@"status":status,@"local":@(local)}];
   if(LabPhotoCanContinue(status,local)){
    [owner presentReturn:target error:nil photo:YES generation:generation];return;
   }
   NSString *message=[@[@"lite_valid",@"not_found"]containsObject:status]?
    @"MAX пока не передал фото. В настройках выберите «Проверить фото».":
    @"Фото не подтверждено. В настройках выберите «Проверить фото».";
   [owner returnFailed:failure message:message];
  }];
 }];
}
- (BOOL)resumeReturn:(BOOL)inspect {
 if(![self.core hasLogin])return NO;
 LabReturnAction action=LabPlanReturn([self returnUnlocked],self.returnGeneration!=0,self.pendingReturnURL!=nil,
   inspect,[self documentsPending],self.core.photoUntil,self.inspectedPhotoUntil,NSDate.date);
 if(action==LabReturnNone){
  // If the app was suspended while the new document was still booting,
  // refresh the page once. Never replay a URL or interrupt an observed PIN flow.
  BOOL reload=self.interruptedPhotoPage&&self.interruptedPhotoPage==self.originalGeneration&&
     self.photoPageGeneration==self.originalGeneration&&!self.photoPageStatus&&![self documentsPending]&&
     self.tabBarController.selectedIndex==0&&!self.web.hidden&&[self returnUnlocked];
  self.interruptedPhotoPage=0;
  if(reload){[self.core log:@"native.photo_boot_resumed" fields:@{}];[self openOriginal:@"/home"];}
  return reload;
 }
 if(action==LabReturnWait){
  if(self.returnStep&&[self returnUnlocked])[self advanceReturn:self.returnGeneration step:self.returnStep];
  return YES;
 }
 BOOL callback=action==LabReturnCallback,photo=![self documentsPending];
 NSURL *url=self.pendingReturnURL;
 if(callback){
  self.pendingReturnURL=nil;
  NSDate *until=photo?self.core.photoUntil:self.core.pendingStateUntil;
  BOOL same=LabReturnMatches(self.pendingReturnDocuments,self.pendingReturnUntil,!photo,until,NSDate.date);
  self.pendingReturnUntil=nil;
  if(!same){[self showError:photo?@"native_photo_not_started":@"callback_state_mismatch"];return NO;}
 }
 [self clearPhotoWarning];self.returnCallback=callback;self.authNeedsOpenID=NO;
 if(photo)self.inspectedPhotoUntil=self.core.photoUntil;
 NSUInteger generation=++self.originalGeneration;self.returnGeneration=generation;
 [self.core log:@"native.return_begin" fields:@{@"kind":photo?@"photo":@"documents",@"callback":@(callback)}];
 [self finishDeleteConsent:NO];self.pendingDocument=nil;
 [self.web evaluateJavaScript:@"window.__labCancelDocuments?.()" completionHandler:nil];
 [self hideNative];self.tabBarController.selectedIndex=0;
 if(self.web.hidden){[self loginForm:@"restore"];if(photo)self.status.text=@"Проверяем фото в MAX…";}
 LabReply launched=^(id target,NSString *error){
  [self advanceReturn:generation step:^(NativeController *owner){
   if(callback||error||!target)[owner presentReturn:target error:error photo:photo generation:generation];
   else [owner inspectPhoto:target generation:generation];
  }];
 };
 if(callback)[self.core callback:url reply:launched];
 else [self.core launch:nil reply:launched];
 return YES;
}
- (void)receiveURL:(NSURL *)url {
 BOOL documents=[self documentsPending];
 if(!url||url.absoluteString.length>4*1024*1024||
    (!LabCallback(url,documents)&&(documents||!LabAppLink(url)))){
  [self.core log:@"native.return_shape" fields:LabLinkShape(url)];[self showError:@"invalid_callback"];return;
 }
 if(![self.core hasLogin]){[self showError:@"login_required"];return;}
 if(self.pendingReturnURL||(self.returnGeneration&&self.returnCallback)){
  [self.core log:@"native.return_ignored" fields:@{@"reason":@"already_pending"}];return;
 }
 self.pendingReturnURL=url;self.pendingReturnDocuments=documents;
 self.pendingReturnUntil=documents?self.core.pendingStateUntil:self.core.photoUntil;
 // The read-only HTTP probe has already finished op160. It is safe to
 // supersede that probe immediately, including while the scene is inactive.
 if(self.returnProbing){self.returnProbing=NO;self.returnGeneration=0;}
 if(![self returnUnlocked]||self.returnGeneration){
  [self.core log:@"native.return_deferred" fields:LabLinkShape(url)];return;
 }
 [self.core cancelBiometry];[self resumeReturn:NO];
}
- (void)menu{[self.notice removeFromSuperview];self.tabBarController.selectedIndex=1;[self.settings refresh];}
- (void)checkBiometry {
 NSDictionary *info=[self.core biometryInfo];
 if(![info[@"available"]boolValue]){
  [self notify:@"Биометрия недоступна. Проверьте настройки устройства и разрешения Lab ID."];return;
 }
 if(![info[@"tokenSaved"]boolValue]){
  if(self.returnGeneration||[self documentsPending]||[self.core.photoUntil timeIntervalSinceNow]>0){
   [self notify:@"Сначала завершите возврат из Госуслуг."];return;
  }
  if(![self.core.preferences[@"display"]isEqual:@"native"]){
   [self notify:@"Настройте биометрию в оригинальном ID или выберите вид Lab ID и включите её при вводе ПИН."];return;
  }
  // Start from the security check even if a one-time QR was already open.
  [self hideNative];self.tabBarController.selectedIndex=0;[self showNative];return;
 }
 [self.core biometry:@"WebAppBiometryRequestAccess" args:@{} reply:^(id value,NSString *error){
  if(error)[self showError:error];
  else{[self.settings refresh];[self notify:@"Биометрия проверена на этом устройстве."];}
 }];
}
- (void)logoutPrompt{UIAlertController *confirm=[UIAlertController alertControllerWithTitle:@"Выйти из Lab ID?" message:@"Локальный вход и защищённые данные будут удалены. Ваш Цифровой ID в MAX сохранится." preferredStyle:UIAlertControllerStyleAlert];[confirm addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[confirm addAction:[UIAlertAction actionWithTitle:@"Выйти" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a){if(self.requiresUnlock||![self.core logout]){[self showError:@"storage_failed"];return;}[self.autoReply suspend];[self hideNative];self.nativeCard=nil;[self clearReturn];self.entryPending=YES;self.originalGeneration++;self.pendingDocument=nil;[self configureOfficialScripts];[self.web loadHTMLString:@"" baseURL:nil];self.settings.lastError=nil;self.settings.navigationController.tabBarItem.badgeValue=nil;[(LabShellController *)self.tabBarController refreshTabs];self.tabBarController.selectedIndex=0;[self resetLogin];[self.settings refresh];}]];[[self presenter]presentViewController:confirm animated:YES completion:nil];}
- (void)notify:(NSString *)message{UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Lab ID" message:message preferredStyle:UIAlertControllerStyleAlert];[a addAction:[UIAlertAction actionWithTitle:@"Понятно" style:UIAlertActionStyleDefault handler:nil]];if(!self.presentedViewController)[[self presenter]presentViewController:a animated:YES completion:nil];}
- (void)exportReport{NSURL *file=[NSURL fileURLWithPath:[NSTemporaryDirectory()stringByAppendingPathComponent:@"lab-id-native-report.json"]];[ [LabJSON(@{@"app":@"Lab ID",@"version":[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]?:@"unknown",@"build":[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"]?:@"unknown",@"events":self.core.events})dataUsingEncoding:NSUTF8StringEncoding] writeToURL:file options:NSDataWritingAtomic|NSDataWritingFileProtectionComplete error:nil];UIActivityViewController *share=[[UIActivityViewController alloc]initWithActivityItems:@[file] applicationActivities:nil];UIView *source=[self presenter].view;share.popoverPresentationController.sourceView=source;share.popoverPresentationController.sourceRect=CGRectMake(source.bounds.size.width/2,source.bounds.size.height/2,1,1);[[self presenter]presentViewController:share animated:YES completion:nil];}
- (void)endAuthBackground{self.authBackgroundArmed=NO;self.authBackgroundRevision++;UIBackgroundTaskIdentifier task=self.authBackgroundTask;self.authBackgroundTask=UIBackgroundTaskInvalid;if(task!=UIBackgroundTaskInvalid)[UIApplication.sharedApplication endBackgroundTask:task];}
- (BOOL)beginAuthBackground{
 if([self.core hasLogin])return NO;if(self.authBackgroundTask!=UIBackgroundTaskInvalid)return YES;
 BOOL other=self.busy||((self.authToken||self.challenge)&&[self.authUntil timeIntervalSinceNow]>0);double seconds=LabAuthBackgroundSeconds(&self->_qrFlow,LabElapsedNow(),other);
 if(seconds<=0){if(self.qrFlow.phase==LabQRWaiting||self.qrFlow.phase==LabQRChecking)LabQRStop(&self->_qrFlow,self.qrFlow.revision,LabQRExpired);return NO;}
 self.authBackgroundStopCause=nil;NSUInteger revision=++self.authBackgroundRevision;__weak typeof(self) weak=self;
 UIBackgroundTaskIdentifier task=[UIApplication.sharedApplication beginBackgroundTaskWithName:@"Lab ID login" expirationHandler:^{dispatch_async(dispatch_get_main_queue(),^{NativeController *owner=weak;if(owner&&owner.authBackgroundRevision==revision)[owner expireAuthBackground:@"system_expired"];});}];self.authBackgroundTask=task;
 if(task==UIBackgroundTaskInvalid){self.authBackgroundStopCause=@"system_denied";[self.core log:@"native.auth_background" fields:@{@"status":@"unavailable",@"cause":@"system_denied"}];return NO;}
 [self.core log:@"native.auth_background" fields:@{@"status":@"prepared"}];return YES;
}
- (void)armAuthBackgroundDeadline{
 if(self.authBackgroundArmed||self.authBackgroundTask==UIBackgroundTaskInvalid||UIApplication.sharedApplication.applicationState!=UIApplicationStateBackground)return;
 self.authBackgroundArmed=YES;BOOL other=self.busy||((self.authToken||self.challenge)&&[self.authUntil timeIntervalSinceNow]>0);double seconds=LabAuthBackgroundSeconds(&self->_qrFlow,LabElapsedNow(),other);
 NSTimeInterval systemSeconds=UIApplication.sharedApplication.backgroundTimeRemaining;BOOL known=isfinite(systemSeconds)&&systemSeconds>=0&&systemSeconds<86400;NSMutableDictionary *fields=[@{@"status":@"started",@"deadlineBudgetMs":@((NSUInteger)(seconds*1000)),@"systemTimeKnown":@(known),@"qrPending":@(self.qrFlow.phase!=LabQRIdle&&self.qrFlow.phase!=LabQRStopped)}mutableCopy];if(known)fields[@"systemRemainingMs"]=@((NSUInteger)(systemSeconds*1000));[self.core log:@"native.auth_background" fields:fields];
 NSUInteger revision=self.authBackgroundRevision;__weak typeof(self) weak=self;
 // iOS owns its expiration handler; our timer is only the challenge watchdog.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(seconds*NSEC_PER_SEC)),dispatch_get_main_queue(),^{NativeController *owner=weak;if(owner&&owner.authBackgroundRevision==revision&&UIApplication.sharedApplication.applicationState==UIApplicationStateBackground)[owner expireAuthBackground:@"challenge_deadline"];});
}
- (void)expireAuthBackground:(NSString *)cause{
 [self endAuthBackground];self.authBackgroundStopCause=[cause isEqual:@"system_expired"]?@"system_expired":@"challenge_deadline";[self.core log:@"native.auth_background" fields:@{@"status":@"expired",@"cause":self.authBackgroundStopCause}];
 if([self.core hasLogin]||UIApplication.sharedApplication.applicationState!=UIApplicationStateBackground)return;
 LabQRStop(&_qrFlow,self.qrFlow.revision,LabQRBackgroundStopReason(&self->_qrFlow,LabElapsedNow()));[self.qrTimer invalidate];self.qrTimer=nil;[self.core close];
}

- (void)resign {
 [self beginAuthBackground];
 [self finishDeleteConsent:NO];
 [self.core setTransportActive:NO];
 [self.core log:@"native.inactive" fields:@{@"qrPending":@(self.qrTrack!=nil)}];
 [self.nativeCard conceal];
 [self.notice removeFromSuperview];UIWindow *window=self.tabBarController.view.window?:self.view.window;if(!window)return;
 if(!self.privacy){
  self.privacy=[UIView new];self.privacy.backgroundColor=BG();self.privacy.translatesAutoresizingMaskIntoConstraints=NO;self.privacy.accessibilityViewIsModal=YES;
  UIImageView *brand=[[UIImageView alloc]initWithImage:[UIImage imageNamed:@"Brand"]];brand.contentMode=UIViewContentModeScaleAspectFit;[brand.heightAnchor constraintEqualToConstant:72].active=YES;
  UILabel *title=[self label:@"Lab ID" size:27];UILabel *hint=[self label:@"Содержимое скрыто" size:15];
  UIStackView *mark=[[UIStackView alloc]initWithArrangedSubviews:@[brand,title,hint]];mark.axis=UILayoutConstraintAxisVertical;mark.spacing=12;mark.translatesAutoresizingMaskIntoConstraints=NO;[mark setCustomSpacing:6 afterView:title];[self.privacy addSubview:mark];
  self.privacyUnlock=[self button:@"Разблокировать" action:@selector(unlock)];self.privacyUnlock.translatesAutoresizingMaskIntoConstraints=NO;[self.privacy addSubview:self.privacyUnlock];
  [NSLayoutConstraint activateConstraints:@[[mark.centerXAnchor constraintEqualToAnchor:self.privacy.centerXAnchor],[mark.centerYAnchor constraintEqualToAnchor:self.privacy.centerYAnchor constant:-24],[mark.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.privacy.leadingAnchor constant:24],[mark.trailingAnchor constraintLessThanOrEqualToAnchor:self.privacy.trailingAnchor constant:-24],[self.privacyUnlock.centerXAnchor constraintEqualToAnchor:self.privacy.centerXAnchor],[self.privacyUnlock.topAnchor constraintEqualToAnchor:mark.bottomAnchor constant:36],[self.privacyUnlock.widthAnchor constraintEqualToConstant:200],[self.privacyUnlock.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.privacy.leadingAnchor constant:24],[self.privacyUnlock.trailingAnchor constraintLessThanOrEqualToAnchor:self.privacy.trailingAnchor constant:-24]]];
 }
 self.privacyUnlock.hidden=YES;
 if(!self.privacy.superview){[window addSubview:self.privacy];[NSLayoutConstraint activateConstraints:@[[self.privacy.topAnchor constraintEqualToAnchor:window.topAnchor],[self.privacy.bottomAnchor constraintEqualToAnchor:window.bottomAnchor],[self.privacy.leadingAnchor constraintEqualToAnchor:window.leadingAnchor],[self.privacy.trailingAnchor constraintEqualToAnchor:window.trailingAnchor]]];}
 [window layoutIfNeeded];
}
- (void)background{
 [self stopResendTimer];
 if(self.returnGeneration&&!self.returnCallback){
  // A read-only check may be restarted after unlock. Discard its old result;
  // an accepted external callback, on the other hand, must never be resubmitted.
  self.returnGeneration=0;self.returnStep=nil;self.inspectedPhotoUntil=nil;self.returnProbing=NO;
 }
 if(self.photoPageGeneration&&self.photoPageGeneration==self.originalGeneration&&!self.photoPageStatus&&
    !self.web.hidden&&!self.returnGeneration)self.interruptedPhotoPage=self.photoPageGeneration;
 // A sheet or an in-flight challenge must never trigger op17 after switching away.
 if(self.captcha||[self.phoneAttempt challengeActiveAt:LabElapsedNow()]){
  [self cancelPhoneAttempt];self.busy=NO;[self showError:@"captcha_cancelled"];
 }
 self.entryPending=YES;[self.autoReply suspend];[self.nativeCard suspend];self.backgroundAt=LabElapsedNow();self.unlockAttempted=NO;self.unlockBusy=NO;self.lockGeneration++;self.unlockApproved=NO;[self.unlockContext invalidate];self.unlockContext=nil;BOOL retained=[self beginAuthBackground];if(retained)[self armAuthBackgroundDeadline];else{LabQRStop(&self->_qrFlow,self.qrFlow.revision,LabQRBackgroundStopReason(&self->_qrFlow,LabElapsedNow()));[self.core close];}[self.core log:@"native.background" fields:@{@"qrPending":@(self.qrTrack!=nil),@"authGraceGranted":@(retained),@"connectionReady":@(self.core.activeConnectionID!=0)}];}
- (void)active {
 [self.core setTransportActive:YES];[self endAuthBackground];
#if TARGET_OS_SIMULATOR
 // UI smoke test on a fresh simulator. No number is entered or submitted.
 if([NSProcessInfo.processInfo.arguments containsObject:@"-LabFocusPhone"]&&[self.stage isEqual:@"phone"]){
  [self.field becomeFirstResponder];
 }
#endif
 if(self.qrFlow.phase!=LabQRStopped)self.authBackgroundStopCause=nil;
 [self.core log:@"native.foreground" fields:@{@"qrPending":@(self.qrTrack!=nil)}];
 if(self.unlockApproved){[self finishUnlock];return;}
 BOOL returned=self.backgroundAt!=0;
 if([self.core hasLogin]&&(self.requiresUnlock||(returned&&LabLockRequired(self.backgroundAt,LabElapsedNow(),[self lockDelay])))){
  self.requiresUnlock=YES;[self resign];
  if(!self.unlockAttempted)[self unlock];
  else self.privacyUnlock.hidden=self.unlockBusy;
  return;
 }
 self.backgroundAt=0;[self updateResendButton];
 if([self resumeReturn:returned]){[self.privacy removeFromSuperview];return;}
 if(self.qrFlow.phase==LabQRStopped){
  if(![self.stage isEqual:@"qr_recovery"])[self showQRRecovery];
 }else if(self.qrTrack)[self pollQR];
 if(self.nativeCard.parentViewController&&self.tabBarController.selectedIndex==0){
  if(returned)[self.nativeCard refresh];
  else [self.nativeCard resumeDisplay];
 }
 // A covered screen may have spent longer than the display limit inactive.
 [self.privacy removeFromSuperview];[self checkEntry];
}
- (void)finishUnlock {
 if(!self.unlockApproved||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
 [self.core setTransportActive:YES];self.unlockApproved=NO;self.requiresUnlock=NO;
 BOOL pending=self.pendingReturnURL!=nil||self.returnGeneration!=0;
 BOOL returnToCard=self.backgroundAt&&!pending&&self.nativeCard.parentViewController&&
                   !self.tabBarController.presentedViewController&&[self.core.preferences[@"display"]isEqual:@"native"];
 if((self.tabBarController.selectedIndex==0||returnToCard)&&!pending)[self.core offerUnlockContext:self.unlockContext];
 else [self.unlockContext invalidate];
 self.unlockContext=nil;self.needsInitialUnlock=NO;self.backgroundAt=0;
 if([self resumeReturn:YES]){[self.privacy removeFromSuperview];return;}
 if(returnToCard)self.tabBarController.selectedIndex=0;
 if([self.core hasLogin]&&(self.authNeedsOpenID||(!self.nativeCard.parentViewController&&self.web.hidden))){
  self.authNeedsOpenID=NO;[self openID];
 }else if(self.nativeCard.parentViewController&&self.tabBarController.selectedIndex==0){
  [self.nativeCard refresh];
 }
 [self.privacy removeFromSuperview];[self checkEntry];
}
- (void)unlock {
 if(!self.requiresUnlock||self.unlockBusy||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
 self.needsInitialUnlock=NO;self.unlockBusy=YES;self.privacyUnlock.hidden=YES;
 BOOL firstAttempt=!self.unlockAttempted;self.unlockAttempted=YES;
 LAContext *context=LAContext.new;self.unlockContext=context;NSUInteger generation=self.lockGeneration;
 // Prefer the policy matching the Keychain ACL. A manual retry or unavailable
 // sensor can still use the device passcode for the app, never for the ID key.
 BOOL useBiometry=firstAttempt&&[self.core.record[@"bioToken"]boolValue]&&[self.core.record[@"bioAllowed"]boolValue]&&
                  [context canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:nil];
 LAPolicy policy=useBiometry?LAPolicyDeviceOwnerAuthenticationWithBiometrics:LAPolicyDeviceOwnerAuthentication;
 if(useBiometry)context.localizedFallbackTitle=@"";
 if(![context canEvaluatePolicy:policy error:nil]){
  self.unlockBusy=NO;self.unlockContext=nil;self.privacyUnlock.hidden=NO;return;
 }
 NSString *reason=[self.core.record[@"bioToken"]boolValue]?@"Открыть Lab ID и получить доступ к Цифровому ID":@"Открыть Lab ID";
 [context evaluatePolicy:policy localizedReason:reason reply:^(BOOL success,NSError *error){
  dispatch_async(dispatch_get_main_queue(),^{
   if(generation!=self.lockGeneration||self.unlockContext!=context)return;
   self.unlockBusy=NO;
   if(success){self.unlockApproved=YES;[self finishUnlock];}
   else{[context invalidate];self.unlockContext=nil;self.privacyUnlock.hidden=NO;}
  });
 }];
}
- (void)shutdown {
 [self stopResendTimer];[self cancelPhoneAttempt];
 [NSNotificationCenter.defaultCenter removeObserver:self];
 [self clearReturn];self.originalGeneration++;self.lockGeneration++;self.requiresUnlock=YES;self.activePage=nil;
 [self.unlockContext invalidate];[self finishDeleteConsent:NO];[self endAuthBackground];
 [self.qrTimer invalidate];LabQRCancel(&_qrFlow);[self.nativeCard suspend];[self.autoReply suspend];
 [self.web.configuration.userContentController removeScriptMessageHandlerForName:@"lab"];
 [self.web stopLoading];[self.core setTransportActive:NO];[self.core shutdown];
}
@end
@interface NativeDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation NativeDelegate
@end

@interface LabSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) NativeController *controller;
@end
@implementation LabSceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
 if(![scene isKindOfClass:UIWindowScene.class]||![session.role isEqual:UIWindowSceneSessionRoleApplication])return;
 self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene *)scene];self.window.backgroundColor=BG();self.window.tintColor=Mint();self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
 self.controller=[NativeController new];[self.controller loadViewIfNeeded];
 UIScreen *display=((UIWindowScene *)scene).screen;
 self.controller.core.screenDescription=[NSString stringWithFormat:@"%.0fx%.0f %.1fx",display.bounds.size.height,display.bounds.size.width,display.scale];
 __weak NativeController *owner=self.controller;
 NSDictionary *actions=@{@"photo":[^{[owner checkPhoto];} copy],@"open":[^{NativeController *c=owner;c.tabBarController.selectedIndex=0;if([c.core hasLogin])[c openID];else[c resetLogin];} copy],@"biometry":[^{[owner checkBiometry];} copy],@"display":[^{[owner options:@"display"];} copy],@"autoreply":[^{[owner options:@"autoreply"];} copy],@"lock":[^{[owner options:@"lock"];} copy],@"brightness":[^{[owner options:@"brightness"];} copy],@"report":[^{[owner exportReport];} copy],@"cancel":[^{NativeController *c=owner;if(![c.core cancelExternal])[c showError:@"operation_busy"];else{[c clearReturn];if(c.web.hidden&&!c.nativeCard.parentViewController&&!c.requiresUnlock)[c openID];}[c.settings refresh];} copy],@"logout":[^{[owner logoutPrompt];} copy]};
 LabSettingsController *settings=[[LabSettingsController alloc]initWithCore:self.controller.core actions:actions];self.controller.settings=settings;
 UINavigationController *settingsNav=[[UINavigationController alloc]initWithRootViewController:settings];settingsNav.navigationBar.prefersLargeTitles=YES;settingsNav.view.backgroundColor=BG();UINavigationBarAppearance *nav=[UINavigationBarAppearance new];[nav configureWithOpaqueBackground];nav.backgroundColor=BG();nav.shadowColor=UIColor.clearColor;nav.titleTextAttributes=@{NSForegroundColorAttributeName:UIColor.whiteColor};nav.largeTitleTextAttributes=@{NSForegroundColorAttributeName:UIColor.whiteColor};settingsNav.navigationBar.standardAppearance=nav;settingsNav.navigationBar.scrollEdgeAppearance=nav;
 UINavigationController *home=[[UINavigationController alloc] initWithRootViewController:self.controller];
 home.navigationBar.standardAppearance=nav;
 home.navigationBar.scrollEdgeAppearance=nav;
 UIButtonConfiguration *brand=[UIButtonConfiguration plainButtonConfiguration];
 brand.title=@"Lab ID";
 brand.baseForegroundColor=UIColor.labelColor;
 brand.contentInsets=NSDirectionalEdgeInsetsZero;
 brand.imagePadding=8;
 // The foreground of icon.svg on an 8-unit grid, without the launch tile.
 // Both strokes are 8 units thick and end at x=27.
 CGSize size=CGSizeMake(19,22);
 UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc]initWithSize:size];
 brand.image=[[renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx){
    CGContextScaleCTM(ctx.CGContext,size.width/27,size.height/31);
    [[UIColor colorWithRed:185/255.0 green:245/255.0 blue:207/255.0 alpha:1] setFill];
    UIRectFill(CGRectMake(0,0,8,31));UIRectFill(CGRectMake(0,23,27,8));
    [[UIColor colorWithRed:243/255.0 green:245/255.0 blue:243/255.0 alpha:1] setFill];
    UIRectFill(CGRectMake(14,0,13,8));UIRectFill(CGRectMake(19,0,8,17));
 }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
 UIButton *logo=[UIButton buttonWithConfiguration:brand primaryAction:[UIAction actionWithHandler:^(UIAction *action){
    NativeController *c=owner;
    if(c.requiresUnlock||c.needsInitialUnlock||![c.core hasLogin])return;
    if(c.nativeCard.parentViewController)[c.nativeCard returnHome];
    else if(c.temporaryOriginal)[c showNative];
    else if(c.canGoBack)[c goBack];
 }]];
 logo.accessibilityLabel=@"Lab ID";
 [logo.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
 self.controller.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc]initWithCustomView:logo];
 self.controller.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithImage:[UIImage systemImageNamed:@"gearshape"] style:UIBarButtonItemStylePlain target:self.controller action:@selector(menu)];
 LabShellController *shell=[LabShellController new];
 shell.viewControllers=@[home,settingsNav];[shell refreshTabs];
 self.window.rootViewController=shell;[self.window makeKeyAndVisible];
 if(options.URLContexts.count==1)[self.controller receiveURL:options.URLContexts.anyObject.URL];
}
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
 if(contexts.count==1)[self.controller receiveURL:contexts.anyObject.URL];
}
- (void)windowScene:(UIWindowScene *)scene performActionForShortcutItem:(UIApplicationShortcutItem *)item completionHandler:(void (^)(BOOL))completion {
 BOOL supported=[item.type isEqual:@"ru.pixdev.labid.open"];
 if(supported)self.controller.tabBarController.selectedIndex=0;
 completion(supported);
}
- (void)sceneDidDisconnect:(UIScene *)scene {
 [self.controller shutdown];self.window.rootViewController=nil;self.controller=nil;self.window=nil;
}
@end
int main(int argc,char *argv[]){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(NativeDelegate.class));}}
